; Interactive regression check; moves only its own test window between monitors.
; AutoHotkey64.exe /ErrorStdOut tests\window-monitor.ahk
#Requires AutoHotkey v2.0+
#SingleInstance Off
#NoTrayIcon
#Warn All, StdOut
#Warn LocalSameAsGlobal, Off
#Include "%A_ScriptDir%\..\lib\Window.ahk"

global HFConfig := 0
global lastMessage := ""
BindHyper(*) {
}
ShowMsg(message, *) {
    global lastMessage
    lastMessage := message
}

OnError(TestError)
OnExit(Cleanup)
src := { l: -1920, t: 0, r: 0, b: 1080 }
dst := { l: 0, t: -200, r: 2560, b: 1240 }
rect := MonitorMoveRect(-1440, 270, 960, 540, src, dst)
Check(rect.x = 800 && rect.y = 250 && rect.w = 960 && rect.h = 540, "preserve size and center")
back := MonitorMoveRect(rect.x, rect.y, rect.w, rect.h, dst, src)
Check(back.x = -1440 && back.y = 270 && back.w = 960 && back.h = 540, "round trip geometry")
small := { l: 0, t: 0, r: 800, b: 600 }
fit := MonitorMoveRect(-1440, 270, 960, 540, src, small)
Check(fit.w = 800 && fit.h = 450 && fit.fitted, "small monitor fits proportionally")
position := MonitorRelativePosition({ x: -1440, y: 270, w: 960, h: 540 }, src)
restored := MonitorMoveRect(fit.x, fit.y, fit.w, fit.h, small, dst, 1, 960, 540, position)
Check(restored.w = 960 && restored.h = 540 && !restored.fitted, "size restored after smaller screen")
Check(restored.x = 800 && restored.y = 250, "center restored after smaller screen")
scaled := MonitorMoveRect(-1440, 270, 960, 540, src, dst, 1.5)
Check(scaled.w = 1440 && scaled.h = 810, "DPI scaling")
originalWindow := WinExist("A")
if (MonitorGetCount() < 2) {
    FileAppend("SKIP: at least two monitors required`n", "*")
    ExitApp(0)
}
logPath := A_Temp "\hf-monitor-" ProcessExist() "-" A_TickCount ".log"
Run('"' A_AhkPath '" /ErrorStdOut "' A_ScriptDir '\window-monitor-fixture.ahk" "' logPath '"',,, &fixturePid)
hwnd := WinWait("ahk_pid " fixturePid, , 5)
Check(hwnd, "fixture started")
source := MonitorGetPrimary()
MonitorGetWorkArea(source, &l, &t, &r, &b)
MoveWindowVisible(hwnd, l + (r - l - 900) // 2, t + (b - t - 600) // 2, 900, 600)
WinActivate("ahk_id " hwnd)
WinWaitActive("ahk_id " hwnd, , 2)
originalSize := WindowVisibleSize(hwnd)
sourceDpi := MonitorEffectiveDpi(source)
Check(IsVisible(hwnd), "fixture starts visible")
Check(WithWindowHidden(hwnd, () => CheckHidden(hwnd)), "operation executes while hidden")
Check(IsVisible(hwnd), "shown after success")
Check(!A_DetectHiddenWindows, "hidden-window detection restored after success")
failed := false
try WithWindowHidden(hwnd, () => FailHidden(hwnd))
catch as e {
    Check(e.Message = "injected failure", "operation failure propagated")
    failed := true
}
Check(failed, "injected error was raised")
Check(IsVisible(hwnd), "shown after failure")
Check(!A_DetectHiddenWindows, "hidden-window detection restored after failure")
Check(!A_IsCritical, "critical state restored after failure")
DetectHiddenWindows(true)
Check(!WithWindowHidden(hwnd, () => false), "false return preserved")
Check(A_DetectHiddenWindows, "enabled hidden-window detection preserved")
DetectHiddenWindows(false)
try FileDelete(logPath)
MoveActiveToMonitor(1)
Sleep 100
CheckHiddenMoves(logPath, "normal move")
Check(IsVisible(hwnd), "normal window shown after move")
Check(WinActive("ahk_id " hwnd), "normal window remains active")
next := source = MonitorGetCount() ? 1 : source + 1
actual := GetWindowWorkArea(hwnd, &nl, &nt, &nr, &nb)
Check(actual = next, "normal window moved to destination")
CheckCentered(hwnd, next, "first move")
CheckLogicalSize(hwnd, originalSize, sourceDpi, next, "first move")
if (MonitorGetCount() >= 3) {
    try FileDelete(logPath)
    MoveActiveToMonitor(1)
    Sleep 100
    third := next = MonitorGetCount() ? 1 : next + 1
    Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = third, "second move destination")
    CheckLogicalSize(hwnd, originalSize, sourceDpi, third, "second move")
    CheckCentered(hwnd, third, "second move")
    CheckHiddenMoves(logPath, "second move")
    UndoSnap()
    Sleep 100
    Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = next, "second move undo")
}
UndoSnap()
Sleep 100
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = source, "normal undo monitor")
MoveActiveToMonitor(-1)
Sleep 100
previous := source = 1 ? MonitorGetCount() : source - 1
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = previous, "previous monitor")
CheckLogicalSize(hwnd, originalSize, sourceDpi, previous, "previous monitor")
UndoSnap()
Sleep 100
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = source, "previous monitor undo")

MonitorGet(source, &sl, &st, , )
actualArea := { l: l, t: t, r: r, b: b, ox: l - sl, oy: t - st }
tinyArea := { l: l, t: t, r: l + 600, b: t + 400 }
MoveWindowVisible(hwnd, l + Round((r - l - originalSize.w) * 0.25),
    t + Round((b - t - originalSize.h) * 0.75), originalSize.w, originalSize.h)
ideal := MonitorSizePreference(hwnd, source, sourceDpi, WindowVisibleRect(hwnd), actualArea)
margins := WindowFrameMargins(hwnd)
target := WithWindowHidden(hwnd, () => MoveWindowToWorkArea(hwnd, false, actualArea, tinyArea, margins, sourceDpi, sourceDpi, ideal))
Check(target.fitted, "small screen caused fit")
RememberMonitorSize(hwnd, source, sourceDpi, ideal)
MoveActiveToMonitor(1)
Sleep 100
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = next, "fitted window moved to larger screen")
CheckLogicalSize(hwnd, originalSize, sourceDpi, next, "size recovered after small screen")
CheckRelativePosition(hwnd, next, 0.25, 0.75, "position recovered after small screen")
UndoSnap()
Sleep 100
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = source, "fitted move undo")
MoveWindowVisible(hwnd, l, t, originalSize.w, originalSize.h)
RememberMonitorSize(hwnd, source, sourceDpi, { w: 2000, h: 1200, position: { x: 0.5, y: 0.5 } })
size := WindowVisibleRect(hwnd)
preference := MonitorSizePreference(hwnd, source, sourceDpi, size, actualArea)
Check(preference.w = 2000 && preference.h = 1200, "fitted size remembered")
Check(preference.position.x = 0.5 && preference.position.y = 0.5, "fitted position remembered")
MoveWindowVisible(hwnd, r - originalSize.w, t, originalSize.w, originalSize.h)
size := WindowVisibleRect(hwnd)
preference := MonitorSizePreference(hwnd, source, sourceDpi, size, actualArea)
Check(preference.w = 2000 && preference.position.x > 0.99, "manual move replaces cached position but retains size")
Check(preference.position.y = 0.5, "manual horizontal move preserves cached vertical position")
MoveWindowVisible(hwnd, l, t, 700, 500)
size := WindowVisibleRect(hwnd)
preference := MonitorSizePreference(hwnd, source, sourceDpi, size, actualArea)
Check(Abs(preference.w - size.w * 96 / sourceDpi) < 0.1, "manual resize invalidates cache")
MoveWindowVisible(hwnd, l, t, originalSize.w, originalSize.h)

WinMaximize("ahk_id " hwnd)
Sleep 100
try FileDelete(logPath)
MoveActiveToMonitor(1)
Sleep 100
CheckHiddenMoves(logPath, "maximized move")
Check(WinGetMinMax("ahk_id " hwnd) = 1, "window stays maximized")
Check(IsVisible(hwnd), "maximized window shown after move")
Check(WinActive("ahk_id " hwnd), "maximized window remains active")
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = next, "maximized destination")
WinGetPos(&maxX, &maxY, &maxW, &maxH, "ahk_id " hwnd)
WinRestore("ahk_id " hwnd)
Sleep 100
WinMaximize("ahk_id " hwnd)
Sleep 100
WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
Check(Abs(maxX - x) <= 5 && Abs(maxY - y) <= 5, "maximized position matches Windows")
Check(Abs(maxW - w) <= 5 && Abs(maxH - h) <= 5, "maximized size matches Windows")
WinRestore("ahk_id " hwnd)
Sleep 100
CheckLogicalSize(hwnd, originalSize, sourceDpi, next, "maximized restore")
WinMaximize("ahk_id " hwnd)
UndoSnap()
Sleep 100
Check(WinGetMinMax("ahk_id " hwnd) = 1, "maximized undo state")
Check(GetWindowWorkArea(hwnd, &l, &t, &r, &b) = source, "maximized undo monitor")
FileAppend("ok monitor move and undo`n", "*")
ExitApp(0)

IsVisible(hwnd) {
    return DllCall("user32\IsWindowVisible", "ptr", hwnd, "int") != 0
}
CheckCentered(hwnd, monitor, label) {
    CheckRelativePosition(hwnd, monitor, 0.5, 0.5, label)
}
CheckRelativePosition(hwnd, monitor, rx, ry, label) {
    rect := WindowVisibleRect(hwnd)
    MonitorGetWorkArea(monitor, &l, &t, &r, &b)
    Check(Abs(rect.x - (l + (r - l - rect.w) * rx)) <= 8
        && Abs(rect.y - (t + (b - t - rect.h) * ry)) <= 8, label " relative position")
}
CheckLogicalSize(hwnd, expected, sourceDpi, monitor, label) {
    size := WindowVisibleSize(hwnd)
    scale := MonitorEffectiveDpi(monitor) / sourceDpi
    Check(Abs(size.w - expected.w * scale) <= 8 && Abs(size.h - expected.h * scale) <= 8,
        label " size " size.w "x" size.h " expected " Round(expected.w * scale) "x" Round(expected.h * scale))
}
CheckHiddenMoves(logPath, label) {
    Check(FileExist(logPath), label " generated position events")
    events := FileRead(logPath)
    Check(InStr(events, "hidden"), label " resized while hidden")
    Check(!InStr(events, "visible"), label " had no visible resizing")
}
CheckHidden(hwnd) {
    Check(!IsVisible(hwnd), "window is hidden during operation")
    Check(A_DetectHiddenWindows, "hidden-window detection enabled during operation")
    Check(A_IsCritical, "monitor move cannot be interrupted")
    return true
}
FailHidden(hwnd) {
    CheckHidden(hwnd)
    throw Error("injected failure")
}
Check(condition, message) {
    if !condition
        throw Error(message)
}
TestError(e, mode) {
    FileAppend("FAIL " e.Message " line " e.Line "`n", "*")
    ExitApp(1)
    return 1
}
Cleanup(*) {
    global hwnd, originalWindow, logPath
    if IsSet(hwnd) && hwnd && WinExist("ahk_id " hwnd)
        WinClose("ahk_id " hwnd)
    if IsSet(logPath) && FileExist(logPath)
        FileDelete(logPath)
    if IsSet(originalWindow) && originalWindow && WinExist("ahk_id " originalWindow)
        WinActivate("ahk_id " originalWindow)
}
