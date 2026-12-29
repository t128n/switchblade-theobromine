# Checks the message and the notification area icon on Windows, and saves a picture of the message.
param([Parameter(Mandatory)][string]$Program, [Parameter(Mandatory)][string]$Picture)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class Win {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct IconId { public int Size; public IntPtr Window; public uint Id; public Guid Guid; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string name, IntPtr title);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
    [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr window, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("shell32.dll")] public static extern int Shell_NotifyIconGetRect(ref IconId id, out Rect rect);
    public static int IconStatus(IntPtr window) {
        var id = new IconId { Window = window, Id = 1 }; Rect r;
        id.Size = Marshal.SizeOf(id);
        return Shell_NotifyIconGetRect(ref id, out r);
    }
}
'@
[void][Win]::SetProcessDpiAwarenessContext([IntPtr](-4))
function Find($class) { [Win]::FindWindowW($class, [IntPtr]::Zero) }

& $Program on 5m
Start-Sleep 1
$message = Find 'SwitchbladeTheobromineAnnounce'
if ($message -eq [IntPtr]::Zero) { throw 'no message on the screen' }
$r = New-Object Win+Rect
[void][Win]::GetWindowRect($message, [ref]$r)
$image = New-Object Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
[Drawing.Graphics]::FromImage($image).CopyFromScreen($r.Left, $r.Top, 0, 0, $image.Size)
$image.Save($Picture)
"message: $($image.Width)x$($image.Height)"

$tray = Find 'SwitchbladeTheobromineTray'
if ($tray -eq [IntPtr]::Zero) { throw 'no icon window' }
$status = [Win]::IconStatus($tray)
if ($status -lt 0) { throw "Explorer does not know the icon ($status)" }
Start-Sleep 3
if ((Find 'SwitchbladeTheobromineAnnounce') -ne [IntPtr]::Zero) { throw 'the message did not go away' }

& $Program off
Start-Sleep 1
if ((Find 'SwitchbladeTheobromineTray') -ne [IntPtr]::Zero) { throw 'the icon outlived Keep Awake' }
'ok: message and icon'
