#define WIN32_LEAN_AND_MEAN
#define UNICODE
#include <windows.h>
#include <shellapi.h>
#include <dwmapi.h>

#include "host.h"

#define WM_ICON (WM_APP + 1)
#define WM_FOLDER (WM_APP + 2)
#define BACK RGB(32, 32, 32)
#define AMBER RGB(245, 165, 36)
#define GREY RGB(150, 150, 150)

int32_t theobromine_keep(int32_t mode) {
    EXECUTION_STATE wanted = ES_CONTINUOUS;
    if (mode != SLEEP_ALLOWED) wanted |= ES_SYSTEM_REQUIRED;
    if (mode == SCREEN_AWAKE) wanted |= ES_DISPLAY_REQUIRED;
    return SetThreadExecutionState(wanted) ? KEPT : SYSTEM_REFUSED;
}

// Switchblade puts each command in a job object that kills whatever the command leaves behind, and
// a normal child joins that job. A child whose parent is the desktop shell joins the shell's job.
int32_t theobromine_start_session(void) {
    wchar_t program[MAX_PATH], command[MAX_PATH + 16];
    DWORD len = GetModuleFileNameW(NULL, program, MAX_PATH);
    if (len == 0 || len == MAX_PATH) return 0;
    wsprintfW(command, L"\"%s\" session", program);

    DWORD shell_id = 0;
    GetWindowThreadProcessId(GetShellWindow(), &shell_id);
    HANDLE shell = shell_id ? OpenProcess(PROCESS_CREATE_PROCESS, FALSE, shell_id) : NULL;
    if (!shell) return 0;
    _Alignas(16) char room[256];
    SIZE_T size = sizeof room;
    STARTUPINFOEXW start = {.StartupInfo.cb = sizeof start, .lpAttributeList = (LPPROC_THREAD_ATTRIBUTE_LIST)room};
    PROCESS_INFORMATION child;
    BOOL ok = InitializeProcThreadAttributeList(start.lpAttributeList, 1, 0, &size) &&
              UpdateProcThreadAttribute(start.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_PARENT_PROCESS, &shell, sizeof shell, NULL, NULL) &&
              CreateProcessW(program, command, NULL, NULL, FALSE, DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP | EXTENDED_STARTUPINFO_PRESENT,
                             NULL, NULL, &start.StartupInfo, &child);
    if (ok) {
        CloseHandle(child.hThread);
        CloseHandle(child.hProcess);
    }
    CloseHandle(shell);
    return ok;
}

static void to_wide(const uint8_t *text, size_t len, wchar_t *out, int cap) {
    int n = MultiByteToWideChar(CP_UTF8, 0, (const char *)text, (int)len, out, cap - 1);
    out[n > 0 ? n : 0] = 0;
}

static HWND new_window(const wchar_t *name, WNDPROC proc, DWORD style) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    WNDCLASSW class = {.lpfnWndProc = proc, .hInstance = GetModuleHandleW(NULL), .lpszClassName = name};
    RegisterClassW(&class);
    return CreateWindowExW(style, name, L"Keep Awake", WS_POPUP, 0, 0, 1, 1, NULL, NULL, class.hInstance, NULL);
}

// Whether a point is on the cup, in a square from 0 to 1. An empty cup shows only its outline.
static bool on_cup(float x, float y, bool filled) {
    bool body = x > 0.12f && x < 0.70f && y > 0.24f && y < 0.70f;
    if (body && y > 0.56f) { // round lower corners
        float cx = x < 0.26f ? 0.26f : x > 0.56f ? 0.56f : x, dx = x - cx, dy = y - 0.56f;
        body = dx * dx + dy * dy < 0.14f * 0.14f;
    }
    bool hollow = !filled && x > 0.20f && x < 0.62f && y > 0.32f && y < 0.62f;
    float hx = x - 0.70f, hy = y - 0.42f, h = hx * hx + hy * hy;
    bool handle = x >= 0.70f && h < 0.17f * 0.17f && h > 0.09f * 0.09f;
    bool saucer = x > 0.06f && x < 0.86f && y > 0.77f && y < 0.85f;
    return (body && !hollow) || handle || saucer;
}

static HICON cup_icon(int size, bool filled, COLORREF color) {
    BITMAPV5HEADER header = {.bV5Size = sizeof header, .bV5Width = size, .bV5Height = -size, .bV5Planes = 1,
                             .bV5BitCount = 32, .bV5Compression = BI_BITFIELDS, .bV5RedMask = 0xff0000,
                             .bV5GreenMask = 0xff00, .bV5BlueMask = 0xff, .bV5AlphaMask = 0xff000000};
    uint32_t *pixels = NULL;
    HDC dc = GetDC(NULL);
    HBITMAP image = CreateDIBSection(dc, (BITMAPINFO *)&header, DIB_RGB_COLORS, (void **)&pixels, NULL, 0);
    ReleaseDC(NULL, dc);
    if (!image) return NULL;
    for (int i = 0; i < size * size; i++) {
        int hits = 0;
        for (int s = 0; s < 16; s++) {
            float x = ((float)(i % size) + ((float)(s % 4) + 0.5f) / 4) / (float)size;
            float y = ((float)(i / size) + ((float)(s / 4) + 0.5f) / 4) / (float)size;
            hits += on_cup(x, y, filled);
        }
        uint32_t alpha = (uint32_t)(hits * 255 / 16);
        pixels[i] = alpha << 24 | (uint32_t)GetRValue(color) << 16 | (uint32_t)GetGValue(color) << 8 | GetBValue(color);
    }
    HBITMAP mask = CreateBitmap(size, size, 1, 1, NULL);
    HICON icon = CreateIconIndirect(&(ICONINFO){.fIcon = TRUE, .hbmMask = mask, .hbmColor = image});
    DeleteObject(mask);
    DeleteObject(image);
    return icon;
}

static struct {
    HWND window;
    wchar_t title[128], detail[256];
    HFONT title_font, detail_font;
    HICON icon;
    int scale; // dots per inch
} message;

static int dots(int points) { return MulDiv(points, message.scale, 96); }

static LRESULT CALLBACK message_proc(HWND window, UINT msg, WPARAM w, LPARAM l) {
    if (msg == WM_TIMER) {
        KillTimer(window, w);
        ShowWindow(window, SW_HIDE);
        return 0;
    }
    if (msg != WM_PAINT) return DefWindowProcW(window, msg, w, l);
    PAINTSTRUCT paint;
    HDC dc = BeginPaint(window, &paint);
    RECT all;
    GetClientRect(window, &all);
    HBRUSH back = CreateSolidBrush(BACK);
    FillRect(dc, &all, back);
    DeleteObject(back);
    DrawIconEx(dc, (all.right - dots(64)) / 2, dots(20), message.icon, dots(64), dots(64), 0, NULL, DI_NORMAL);
    SetBkMode(dc, TRANSPARENT);
    SelectObject(dc, message.title_font);
    SetTextColor(dc, RGB(255, 255, 255));
    DrawTextW(dc, message.title, -1, &(RECT){0, dots(94), all.right, dots(130)}, DT_CENTER | DT_SINGLELINE | DT_NOPREFIX);
    SelectObject(dc, message.detail_font);
    SetTextColor(dc, RGB(190, 190, 190));
    DrawTextW(dc, message.detail, -1, &(RECT){0, dots(130), all.right, dots(156)}, DT_CENTER | DT_SINGLELINE | DT_NOPREFIX);
    EndPaint(window, &paint);
    return 0;
}

static HFONT font(int points, int weight) {
    return CreateFontW(-dots(points), 0, 0, 0, weight, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
}

static int text_width(HDC dc, HFONT with, const wchar_t *text) {
    SIZE size = {0};
    SelectObject(dc, with);
    GetTextExtentPoint32W(dc, text, (int)wcslen(text), &size);
    return size.cx;
}

void theobromine_show(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t mode) {
    if (!message.window) {
        message.window = new_window(L"SwitchbladeTheobromineMessage", message_proc,
                                    WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_LAYERED | WS_EX_TRANSPARENT);
        DwmSetWindowAttribute(message.window, DWMWA_WINDOW_CORNER_PREFERENCE, &(int){DWMWCP_ROUND}, sizeof(int));
        SetLayeredWindowAttributes(message.window, 0, 242, LWA_ALPHA);
    }
    HWND window = message.window;
    to_wide(title, title_len, message.title, ARRAYSIZE(message.title));
    to_wide(detail, detail_len, message.detail, ARRAYSIZE(message.detail));

    POINT mouse = {0};
    GetCursorPos(&mouse);
    MONITORINFO monitor = {.cbSize = sizeof monitor};
    GetMonitorInfoW(MonitorFromPoint(mouse, MONITOR_DEFAULTTOPRIMARY), &monitor);
    // Move to that monitor first, so that the window reports its scale.
    SetWindowPos(window, NULL, monitor.rcWork.left, monitor.rcWork.top, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
    message.scale = (int)GetDpiForWindow(window);
    DeleteObject(message.title_font);
    DeleteObject(message.detail_font);
    if (message.icon) DestroyIcon(message.icon);
    message.title_font = font(22, FW_SEMIBOLD);
    message.detail_font = font(14, FW_NORMAL);
    message.icon = cup_icon(dots(64), mode != SLEEP_ALLOWED, mode == SLEEP_ALLOWED ? GREY : AMBER);

    HDC dc = GetDC(window);
    int title_width = text_width(dc, message.title_font, message.title);
    int detail_width = text_width(dc, message.detail_font, message.detail);
    ReleaseDC(window, dc);
    int width = max(max(title_width, detail_width) + dots(64), dots(300)), height = dots(176);
    int area_width = monitor.rcWork.right - monitor.rcWork.left, area_height = monitor.rcWork.bottom - monitor.rcWork.top;
    SetWindowPos(window, HWND_TOPMOST, monitor.rcWork.left + (area_width - width) / 2,
                 monitor.rcWork.top + area_height * 82 / 100 - height, width, height, SWP_NOACTIVATE | SWP_SHOWWINDOW);
    InvalidateRect(window, NULL, TRUE);
    SetTimer(window, 1, 2500, NULL);
}

static struct {
    HWND window;
    NOTIFYICONDATAW data;
    bool shown;
    Mode mode;
    wchar_t status[128];
    UINT taskbar_created;
    HANDLE changes;
    Event event;
} icon;

static LRESULT CALLBACK icon_proc(HWND window, UINT msg, WPARAM w, LPARAM l) {
    if (msg == WM_CLOSE) { // for example from taskkill
        icon.event = USER_ALLOWS_SLEEP;
        return 0;
    }
    if (msg == WM_FOLDER) {
        if (icon.event == TIME_PASSED) icon.event = FOLDER_CHANGED;
        EndMenu(); // an open menu would hold up the answer
        return 0;
    }
    if (msg == icon.taskbar_created && msg != 0 && icon.shown) Shell_NotifyIconW(NIM_ADD, &icon.data); // Explorer restarted
    if (msg == WM_ICON && (LOWORD(l) == WM_LBUTTONUP || LOWORD(l) == WM_RBUTTONUP)) {
        HMENU menu = CreatePopupMenu();
        AppendMenuW(menu, MF_STRING | MF_GRAYED, 0, icon.status);
        AppendMenuW(menu, MF_SEPARATOR, 0, NULL);
        AppendMenuW(menu, MF_STRING | (icon.mode == SCREEN_AWAKE ? MF_CHECKED : 0u), USER_SWITCHES_SCREEN, L"Keep screen on");
        AppendMenuW(menu, MF_STRING, USER_ALLOWS_SLEEP, L"Allow sleep");
        POINT mouse;
        GetCursorPos(&mouse);
        SetForegroundWindow(window); // without this, the menu stays open when the user clicks elsewhere
        int choice = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY, mouse.x, mouse.y, 0, window, NULL);
        DestroyMenu(menu);
        if (choice) icon.event = (Event)choice;
        return 0;
    }
    return DefWindowProcW(window, msg, w, l);
}

// Runs on a system thread. A message, unlike a handle, also gets through while a menu is open.
static void CALLBACK folder_changed(void *context, BOOLEAN timed_out) {
    (void)context, (void)timed_out;
    PostMessageW(icon.window, WM_FOLDER, 0, 0);
    FindNextChangeNotification(icon.changes);
}

static void update_icon(void) {
    bool wanted = icon.mode != SLEEP_ALLOWED;
    HICON before = icon.data.hIcon;
    if (wanted) {
        icon.data.hIcon = cup_icon(GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForSystem()), icon.mode == SCREEN_AWAKE, AMBER);
        lstrcpynW(icon.data.szTip, icon.status, ARRAYSIZE(icon.data.szTip));
        if (!Shell_NotifyIconW(NIM_MODIFY, &icon.data)) Shell_NotifyIconW(NIM_ADD, &icon.data);
    } else if (icon.shown) {
        Shell_NotifyIconW(NIM_DELETE, &icon.data); // Windows keeps the icon of a process that ends without this
        icon.data.hIcon = NULL;
    }
    if (before && before != icon.data.hIcon) DestroyIcon(before);
    icon.shown = wanted;
}

int32_t theobromine_wait(int32_t mode, const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len,
                         const uint8_t *folder, size_t folder_len, uint32_t seconds) {
    (void)badge, (void)badge_len; // the notification area shows no text
    if (!icon.window) {
        icon.window = new_window(L"SwitchbladeTheobromineIcon", icon_proc, 0);
        icon.taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
        icon.data = (NOTIFYICONDATAW){.cbSize = sizeof icon.data, .hWnd = icon.window, .uID = 1,
                                      .uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP, .uCallbackMessage = WM_ICON};
        wchar_t path[1024];
        HANDLE registration;
        to_wide(folder, folder_len, path, ARRAYSIZE(path));
        icon.changes = FindFirstChangeNotificationW(path, FALSE, FILE_NOTIFY_CHANGE_FILE_NAME);
        if (icon.changes != INVALID_HANDLE_VALUE)
            RegisterWaitForSingleObject(&registration, icon.changes, folder_changed, NULL, INFINITE, WT_EXECUTEDEFAULT);
    }
    icon.mode = (Mode)mode;
    to_wide(status, status_len, icon.status, ARRAYSIZE(icon.status));
    update_icon();

    uint64_t end = GetTickCount64() + (uint64_t)seconds * 1000;
    while (icon.event == TIME_PASSED) {
        MSG msg;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        uint64_t now = GetTickCount64();
        if (now >= end) break;
        if (icon.event == TIME_PASSED) MsgWaitForMultipleObjectsEx(0, NULL, (DWORD)(end - now), QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    }
    Event what = icon.event;
    icon.event = TIME_PASSED;
    return what;
}
