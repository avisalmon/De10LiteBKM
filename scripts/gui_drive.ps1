# Drive a desktop tool's window (Quartus, its Programmer, RTL Viewer, Signal Tap...) for lesson screenshots:
# click, double-click, type, press keys, and capture. Real mouse and keyboard input (SendInput), so it takes over the
# PC's mouse while it runs: only when nobody is using the PC, or with their OK.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File scripts\gui_drive.ps1 -Title "Quartus Prime Lite Edition - *" `
#       [-Move 1400x1000] [-Click 563,75] [-Double 70,185] [-Right x,y] [-Keys "^l"] [-Type "text"]
#       [-Wait 2] [-Shot out.png] [-Screen out.png] [-List]
#
# Coordinates are pixels inside the window, as in a -Shot picture of it (the script is DPI aware, so they are the
# same physical pixels PrintWindow captures). Actions run in this order: Move, Click, Double, Right, Keys, Type, Wait,
# Shot, Screen. -Shot captures the window alone (works when covered); -Screen captures the window's area of the
# screen (menus and pop-up dialogs are separate windows: only -Screen shows them). -List prints visible windows.
# Keys use SendKeys syntax (^ Ctrl, % Alt, + Shift, {ENTER}, {TAB}, {DOWN}) for keys and shortcuts only; text goes in
# with -Type (pasted, so the keyboard layout does not matter). Both go to the window in front, which this script
# brings forward first. Quartus ignored WScript.Shell SendKeys (2026-12-27): this uses SendInput.
param(
  [string]$Title = "",
  [string]$Move = "",
  [string]$Click = "", [string]$Double = "", [string]$Right = "",
  [string]$Keys = "", [string]$Type = "",
  [double]$Wait = 0,
  [string]$Shot = "", [string]$Screen = "",
  [switch]$List
)
Add-Type -AssemblyName System.Drawing, System.Windows.Forms
Add-Type @"
using System; using System.Text; using System.Runtime.InteropServices;
public class GD {
  public delegate bool Cb(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool EnumWindows(Cb cb, IntPtr l);
  [DllImport("user32.dll")] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool r);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr dc, uint f);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint f, UIntPtr e);
  [DllImport("user32.dll")] public static extern void SwitchToThisWindow(IntPtr h, bool alt);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  public struct RECT { public int Left, Top, Right, Bottom; }
}
"@
[GD]::SetProcessDPIAware() | Out-Null

function Get-Windows {
  $script:wins = @()
  [GD]::EnumWindows({ param($hw, $l)
    $sb = New-Object System.Text.StringBuilder 512
    [GD]::GetWindowText($hw, $sb, 512) | Out-Null
    if ([GD]::IsWindowVisible($hw) -and $sb.Length -gt 0) { $script:wins += ,@($hw, $sb.ToString()) }
    return $true }, [IntPtr]::Zero) | Out-Null
  return $script:wins
}
if ($List) { Get-Windows | ForEach-Object { $_[1] }; exit 0 }
$h = [IntPtr]::Zero
foreach ($w in Get-Windows) { if ($w[1] -like $Title) { $h = $w[0]; break } }
if ($h -eq [IntPtr]::Zero) { Write-Output "FAIL: no window like '$Title'"; exit 1 }

# bring it forward only if it is not already: a tap of Alt lets SetForegroundWindow work from a background process,
# but in Qt that tap also moves the keyboard focus to the menu bar (or closes an open menu), so never tap when the
# window, or a menu or dialog of the same program, is already in front
$p1 = 0; $p2 = 0
[GD]::GetWindowThreadProcessId($h, [ref]$p1) | Out-Null
[GD]::GetWindowThreadProcessId([GD]::GetForegroundWindow(), [ref]$p2) | Out-Null
if ($p1 -ne $p2) {
  [GD]::ShowWindow($h, 9) | Out-Null
  [GD]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero); [GD]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
  [GD]::SetForegroundWindow($h) | Out-Null
  Start-Sleep -Milliseconds 400
}
if ($Move) { $wh = $Move -split "x"; [GD]::MoveWindow($h, 0, 0, [int]$wh[0], [int]$wh[1], $true) | Out-Null; Start-Sleep -Milliseconds 600 }
$r = New-Object GD+RECT
[GD]::GetWindowRect($h, [ref]$r) | Out-Null

function Mouse($xy, $down, $up, $times) {
  $p = $xy -split ","; $x = $r.Left + [int]$p[0]; $y = $r.Top + [int]$p[1]
  # arrive with a small move first: Qt only opens a menu it has seen the mouse move onto
  [GD]::SetCursorPos($x + 12, $y + 6) | Out-Null; Start-Sleep -Milliseconds 120
  [GD]::SetCursorPos($x, $y) | Out-Null; Start-Sleep -Milliseconds 200
  for ($i = 0; $i -lt $times; $i++) {
    [GD]::mouse_event($down, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40
    [GD]::mouse_event($up, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 70
  }
  Start-Sleep -Milliseconds 300
}
if ($Click)  { Mouse $Click 0x02 0x04 1 }
if ($Double) { Mouse $Double 0x02 0x04 2 }
if ($Right)  { Mouse $Right 0x08 0x10 1 }
if ($Keys)   { [System.Windows.Forms.SendKeys]::SendWait($Keys); Start-Sleep -Milliseconds 300 }
# -Type pastes through the clipboard: typed characters follow the keyboard layout (a Hebrew layout turned ';' into a letter)
if ($Type)   { [System.Windows.Forms.Clipboard]::SetText($Type); [System.Windows.Forms.SendKeys]::SendWait("^v"); Start-Sleep -Milliseconds 300 }
if ($Wait -gt 0) { Start-Sleep -Milliseconds ([int]($Wait * 1000)) }

[GD]::GetWindowRect($h, [ref]$r) | Out-Null
$w = $r.Right - $r.Left; $hh = $r.Bottom - $r.Top
if ($Shot) {
  $bmp = New-Object System.Drawing.Bitmap $w, $hh
  $g = [System.Drawing.Graphics]::FromImage($bmp); $dc = $g.GetHdc()
  [GD]::PrintWindow($h, $dc, 2) | Out-Null
  $g.ReleaseHdc($dc); $g.Dispose(); $bmp.Save($Shot, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
  Write-Output "OK: $Shot ${w}x${hh}"
}
if ($Screen) {
  $bmp = New-Object System.Drawing.Bitmap $w, $hh
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.CopyFromScreen($r.Left, $r.Top, 0, 0, (New-Object System.Drawing.Size $w, $hh))
  $g.Dispose(); $bmp.Save($Screen, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
  Write-Output "OK: $Screen ${w}x${hh} (screen)"
}
if (-not $Shot -and -not $Screen) { Write-Output "OK: window at $($r.Left),$($r.Top) size ${w}x${hh}" }
