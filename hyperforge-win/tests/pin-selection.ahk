; Interactive regression check: briefly moves the pointer over a test window.
; AutoHotkey64.exe /ErrorStdOut tests\pin-selection.ahk
#Requires AutoHotkey v2.0+
#SingleInstance Off
#NoTrayIcon
#Warn All, StdOut
#Include "%A_ScriptDir%\..\lib\Pin.ahk"

; Isolate selection from application hotkeys, modifiers, and notification windows.
BindHyper(*) {
    throw Error("Hotkey registration is not part of this test")
}
ReleaseHyperModifiers(*) {
    throw Error("Modifier handling is not part of this test")
}
RestoreHyperModifiers(*) {
    throw Error("Modifier handling is not part of this test")
}
ShowMsg(*) {
}

CoordMode("Mouse", "Screen")
SendMode("Event")
oldDpi := DllCall("SetThreadDpiAwarenessContext", "ptr", -3, "ptr")
MouseGetPos(&originalX, &originalY)
originalWindow := WinExist("A")
fixture := Gui("+AlwaysOnTop -DPIScale", "HyperForge selection regression")
fixture.MarginX := fixture.MarginY := 0
fixtureEdit := fixture.AddEdit("w500 h300", "Dragging here must not select this text.")
fixture.Show("w500 h300")
fixtureEdit.Focus()
WinGetClientPos(&fx, &fy, , , "ahk_id " fixture.Hwnd)
SendMessage(0xB1, 0, 0, fixtureEdit)
mouseMessages := 0
OnMessage(0x201, TrackUnderlyingMouse)
OnMessage(0x202, TrackUnderlyingMouse)
OnError(TestError)
OnExit(Cleanup)
SetTimer(Timeout, -10000)

for scenario in ["forward", "reverse", "cancel"] {
    startX := fx + (scenario = "reverse" ? 350 : 50)
    startY := fy + (scenario = "reverse" ? 200 : 50)
    endX := fx + (scenario = "reverse" ? 50 : 350)
    endY := fy + (scenario = "reverse" ? 50 : 200)
    MouseMove(startX, startY, 0)
    phase := 0
    SetTimer(DriveDrag, 100)
    selectedRegion := _selectScreenRegion()
    SetTimer(DriveDrag, 0)
    if (scenario = "cancel") {
        if IsObject(selectedRegion)
            throw Error("Cancelled drag returned a region")
    } else {
        if !IsObject(selectedRegion) || selectedRegion.w != 300 || selectedRegion.h != 150 {
            dimensions := IsObject(selectedRegion) ? selectedRegion.w "x" selectedRegion.h : "no region"
            throw Error("Unexpected dimensions for " scenario " drag: " dimensions)
        }
    }
    if mouseMessages
        throw Error("Underlying app received " mouseMessages " mouse messages")
    if SendMessage(0xB0, 0, 0, fixtureEdit) != 0
        throw Error("Underlying text selection changed")
    if WinExist("HyperForge Region Input ahk_pid " ProcessExist())
        throw Error("Input shield was not removed")
}
FileAppend("ok 3 selection scenarios: no mouse input or text selection underneath`n", "*")
ExitApp(0)

DriveDrag() {
    global phase
    switch ++phase {
        case 1:
            shield := WinExist("HyperForge Region Input ahk_pid " ProcessExist())
            if !shield || !DllCall("IsWindowVisible", "ptr", shield) {
                phase--
                return
            }
            hit := DllCall("WindowFromPoint", "int64", (startX & 0xFFFFFFFF) | (startY << 32), "ptr")
            if hit != shield
                throw Error("Initial press is not protected by the input shield")
            SendEvent("{LButton down}")
        case 2:
            if !DllCall("IsWindowVisible", "ptr", HF_RegionSelectionHwnd) {
                phase--
                return
            }
            MouseMove(endX, endY, 0)
        case 3:
            WinGetPos(, , &width, &height, "ahk_id " HF_RegionSelectionHwnd)
            if (width != 300 || height != 150) {
                phase--
                return
            }
            if (scenario = "cancel")
                SendEvent("{Escape down}")
            else
                SendEvent("{LButton up}")
        case 4:
            SendEvent("{LButton up}{Escape up}")
    }
}

TrackUnderlyingMouse(wParam, lParam, msg, hwnd) {
    global mouseMessages
    if (hwnd = fixture.Hwnd || hwnd = fixtureEdit.Hwnd) {
        mouseMessages++
        FileAppend("Unexpected mouse message " Format("0x{:X}", msg) " in " scenario "`n", "*")
    }
}

Timeout() {
    details := ""
    if HF_RegionSelectionHwnd {
        WinGetPos(&sx, &sy, &sw, &sh, "ahk_id " HF_RegionSelectionHwnd)
        details := " selection=" sx "," sy " " sw "x" sh
    }
    FileAppend("FAIL selection timed out in " scenario " phase " phase details "`n", "*")
    ExitApp(1)
}

TestError(e, *) {
    FileAppend("FAIL " e.Message " at line " e.Line "`n", "*")
    ExitApp(1)
}

Cleanup(*) {
    OnMessage(0x201, TrackUnderlyingMouse, 0)
    OnMessage(0x202, TrackUnderlyingMouse, 0)
    if GetKeyState("LButton")
        SendEvent("{LButton up}")
    if GetKeyState("Escape")
        SendEvent("{Escape up}")
    fixture.Destroy()
    MouseMove(originalX, originalY, 0)
    if originalWindow && WinExist("ahk_id " originalWindow)
        WinActivate("ahk_id " originalWindow)
    if oldDpi
        DllCall("SetThreadDpiAwarenessContext", "ptr", oldDpi, "ptr")
}
