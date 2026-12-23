; Separate-process fixture for window-monitor.ahk.
#Requires AutoHotkey v2.0+
#SingleInstance Off
#NoTrayIcon

Persistent
logPath := A_Args[1]
fixture := Gui("+Resize -DPIScale", "HyperForge monitor regression")
fixture.OnEvent("Close", (*) => ExitApp())
fixture.Show("w500 h400")
OnMessage(0x46, ObservePositionChange)

ObservePositionChange(wParam, lParam, msg, hwnd) {
    global fixture, logPath
    if hwnd != fixture.Hwnd
        return
    flags := NumGet(lParam, 2 * A_PtrSize + 16, "uint")
    if !(flags & 0xC0) && (flags & 3) != 3
        FileAppend(DllCall("user32\IsWindowVisible", "ptr", hwnd, "int") ? "visible`n" : "hidden`n", logPath)
}
