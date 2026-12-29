#define WIN32_LEAN_AND_MEAN
#define UNICODE
#include <windows.h>
#include <shellapi.h>
#include <dwmapi.h>

#include "ui.h"

#define ANNOUNCE_CLASS L"SwitchbladeTheobromineAnnounce"
#define TRAY_CLASS L"SwitchbladeTheobromineTray"
#define WM_TRAY (WM_APP + 1)
#define BACK RGB(32, 32, 32)
#define AMBER RGB(245, 165, 36)
#define GREY RGB(150, 150, 150)

static void to_wide(const uint8_t *text, size_t len, wchar_t *out, int cap) {
    int n = MultiByteToWideChar(CP_UTF8, 0, (const char *)text, (int)len, out, cap - 1);
    out[n > 0 ? n : 0] = 0;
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

// Handles events for `ms` milliseconds, or until `*done` is set.
static void run_for(uint64_t ms, const volatile bool *done) {
    uint64_t end = GetTickCount64() + ms;
    while (!*done) {
        MSG msg;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        uint64_t now = GetTickCount64();
        if (*done || now >= end) return;
        MsgWaitForMultipleObjectsEx(0, NULL, (DWORD)(end - now), QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    }
}

static struct {
    wchar_t title[128], detail[256];
    HFONT title_font, detail_font;
    HICON icon;
    int scale; // dots per inch
    volatile bool done;
} message;

static int dots(int points) { return MulDiv(points, message.scale, 96); }

static LRESULT CALLBACK announce_proc(HWND window, UINT msg, WPARAM w, LPARAM l) {
    if (msg == WM_CLOSE) {
        message.done = true;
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

int32_t theobromine_announce(const uint8_t *title, size_t title_len, const uint8_t *detail, size_t detail_len, int32_t awake) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    // Only the newest message stays on the screen.
    for (HWND old = NULL; (old = FindWindowExW(NULL, old, ANNOUNCE_CLASS, NULL));) PostMessageW(old, WM_CLOSE, 0, 0);

    WNDCLASSW class = {.lpfnWndProc = announce_proc, .hInstance = GetModuleHandleW(NULL), .lpszClassName = ANNOUNCE_CLASS};
    RegisterClassW(&class);
    HWND window = CreateWindowExW(WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_LAYERED | WS_EX_TRANSPARENT,
                                  ANNOUNCE_CLASS, L"Keep Awake", WS_POPUP, 0, 0, 1, 1, NULL, NULL, class.hInstance, NULL);
    if (!window) return THEOBROMINE_NO_UI;

    to_wide(title, title_len, message.title, 128);
    to_wide(detail, detail_len, message.detail, 256);
    POINT mouse = {0};
    GetCursorPos(&mouse);
    MONITORINFO monitor = {.cbSize = sizeof monitor};
    GetMonitorInfoW(MonitorFromPoint(mouse, MONITOR_DEFAULTTOPRIMARY), &monitor);
    // Move to that monitor first, so that the window reports its scale.
    SetWindowPos(window, NULL, monitor.rcWork.left, monitor.rcWork.top, 1, 1, SWP_NOZORDER | SWP_NOACTIVATE);
    message.scale = (int)GetDpiForWindow(window);
    message.title_font = font(22, FW_SEMIBOLD);
    message.detail_font = font(14, FW_NORMAL);
    message.icon = cup_icon(dots(64), awake != 0, awake ? AMBER : GREY);

    HDC dc = GetDC(window);
    int title_width = text_width(dc, message.title_font, message.title);
    int detail_width = text_width(dc, message.detail_font, message.detail);
    ReleaseDC(window, dc);
    int width = max(max(title_width, detail_width) + dots(64), dots(300)), height = dots(176);
    int area_width = monitor.rcWork.right - monitor.rcWork.left, area_height = monitor.rcWork.bottom - monitor.rcWork.top;
    DwmSetWindowAttribute(window, DWMWA_WINDOW_CORNER_PREFERENCE, &(int){DWMWCP_ROUND}, sizeof(int));
    SetLayeredWindowAttributes(window, 0, 242, LWA_ALPHA);
    SetWindowPos(window, HWND_TOPMOST, monitor.rcWork.left + (area_width - width) / 2,
                 monitor.rcWork.top + area_height * 82 / 100 - height, width, height, SWP_NOACTIVATE | SWP_SHOWWINDOW);
    run_for(2500, &message.done);
    DestroyWindow(window);
    return THEOBROMINE_TIME_PASSED;
}

static struct {
    HWND window;
    NOTIFYICONDATAW icon;
    wchar_t status[128];
    bool screen_on;
    int32_t choice;
    volatile bool done;
    UINT taskbar_created;
} tray;

static void choose(int32_t choice) {
    tray.choice = choice;
    tray.done = true;
}

static LRESULT CALLBACK tray_proc(HWND window, UINT msg, WPARAM w, LPARAM l) {
    if (msg == WM_CLOSE || msg == WM_ENDSESSION) {
        choose(THEOBROMINE_CLOSE);
        return 0;
    }
    if (msg == tray.taskbar_created && msg != 0) Shell_NotifyIconW(NIM_ADD, &tray.icon); // Explorer restarted
    if (msg == WM_TRAY && (LOWORD(l) == WM_LBUTTONUP || LOWORD(l) == WM_RBUTTONUP)) {
        HMENU menu = CreatePopupMenu();
        AppendMenuW(menu, MF_STRING | MF_GRAYED, 0, tray.status);
        AppendMenuW(menu, MF_SEPARATOR, 0, NULL);
        AppendMenuW(menu, MF_STRING | (tray.screen_on ? MF_CHECKED : 0u), THEOBROMINE_TOGGLE_SCREEN, L"Keep screen on");
        AppendMenuW(menu, MF_STRING, THEOBROMINE_ALLOW_SLEEP, L"Allow sleep");
        POINT mouse;
        GetCursorPos(&mouse);
        SetForegroundWindow(window); // without this, the menu stays open when the user clicks elsewhere
        int choice = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY, mouse.x, mouse.y, 0, window, NULL);
        DestroyMenu(menu);
        if (choice) choose(choice);
        return 0;
    }
    return DefWindowProcW(window, msg, w, l);
}

int32_t theobromine_wait(const uint8_t *status, size_t status_len, const uint8_t *badge, size_t badge_len, int32_t screen_on, uint32_t seconds) {
    (void)badge, (void)badge_len; // the notification area shows no text
    if (!tray.window) {
        SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        WNDCLASSW class = {.lpfnWndProc = tray_proc, .hInstance = GetModuleHandleW(NULL), .lpszClassName = TRAY_CLASS};
        RegisterClassW(&class);
        tray.window = CreateWindowExW(0, TRAY_CLASS, L"Keep Awake", WS_POPUP, 0, 0, 0, 0, NULL, NULL, class.hInstance, NULL);
        if (!tray.window) return THEOBROMINE_NO_UI;
        tray.taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
        tray.screen_on = screen_on != 0;
        tray.icon = (NOTIFYICONDATAW){.cbSize = sizeof tray.icon, .hWnd = tray.window, .uID = 1,
                                      .uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP, .uCallbackMessage = WM_TRAY,
                                      .hIcon = cup_icon(GetSystemMetricsForDpi(SM_CXSMICON, GetDpiForSystem()), tray.screen_on, AMBER)};
    }
    to_wide(status, status_len, tray.status, 128);
    lstrcpynW(tray.icon.szTip, tray.status, ARRAYSIZE(tray.icon.szTip));
    if (!Shell_NotifyIconW(NIM_MODIFY, &tray.icon)) Shell_NotifyIconW(NIM_ADD, &tray.icon);

    tray.choice = THEOBROMINE_TIME_PASSED;
    tray.done = false;
    run_for((uint64_t)seconds * 1000, &tray.done);
    // Windows keeps the icon of a process that ends without removing it.
    if (tray.choice == THEOBROMINE_CLOSE) Shell_NotifyIconW(NIM_DELETE, &tray.icon);
    return tray.choice;
}

int32_t theobromine_close(void) {
    HWND window = FindWindowW(TRAY_CLASS, NULL);
    return window && PostMessageW(window, WM_CLOSE, 0, 0);
}
