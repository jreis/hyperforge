; HFBridge.ahk — `HF_*` verbs for user Scripts (Hyper + J), mirrors macOS HyperForge's
; `HF.*` JavaScript bridge (ScriptStore.swift) one-for-one where a Windows equivalent
; exists. Each Scripts\*.ahk file runs as its own AutoHotkey process (see Scripts.ahk),
; so this is a plain #Include, not a shared-state API — every call re-resolves the
; active window / clipboard / config fresh.
;
;   #Include "%A_ScriptDir%\..\lib\HFBridge.ahk"   (or the absolute path Scripts.ahk seeds)
;
; HF_Snap(position)       — "left" "right" "top" "bottom" "max" "center"
;                            "tl" "tr" "bl" "br" "thirdLeft" "thirdCenter" "thirdRight"
;                            "twoThirdsLeft" "twoThirdsRight" "almostMax"
; HF_Notify(message)      — toast (respects general.toasts like the rest of HyperForge)
; HF_Log(message)         — appends to scripts.log under %APPDATA%\HyperForge
; HF_ClipboardGet()       — current clipboard text
; HF_ClipboardSet(text)   — replace clipboard text
; HF_PasteText(text)      — set clipboard then send Ctrl+V
; HF_PressKey(chord)      — Send() a chord verbatim, AHK syntax (e.g. "^!4", "{F5}")
; HF_LaunchApp(pathOrExe) — run / focus / minimize-cycle, same as Hyper app-launch chords
; HF_RunShortcut(name)    — run "<shortcuts_dir>\<name>.ps1" (Windows has no Shortcuts.app;
;                            named PowerShell scripts are the closest reusable-action analog)
; HF_Sleep(ms)

HF_Snap(position) {
    hwnd := WinExist("A")
    if !hwnd
        return false
    if (position = "center") {
        MonitorGetWorkArea(, &L, &T, &R, &B)
        HF_CenterActiveWindow(hwnd, L, T, R, B)
        return true
    }
    rect := HF_SnapRect(position)
    if !IsObject(rect)
        return false
    MonitorGetWorkArea(, &L, &T, &R, &B)
    w := R - L, h := B - T
    x := L + Round(w * rect.rx), y := T + Round(h * rect.ry)
    nw := Round(w * rect.rw), nh := Round(h * rect.rh)
    try WinRestore("ahk_id " hwnd)
    WinMove x, y, nw, nh, "ahk_id " hwnd
    return true
}

; rx/ry/rw/rh are fractions of the work area (0..1) — same layout as macOS WindowManager.
HF_SnapRect(position) {
    switch position {
        case "left":           return { rx: 0,   ry: 0,   rw: 0.5, rh: 1 }
        case "right":          return { rx: 0.5, ry: 0,   rw: 0.5, rh: 1 }
        case "top":            return { rx: 0,   ry: 0,   rw: 1,   rh: 0.5 }
        case "bottom":         return { rx: 0,   ry: 0.5, rw: 1,   rh: 0.5 }
        case "max":            return { rx: 0,   ry: 0,   rw: 1,   rh: 1 }
        case "tl":             return { rx: 0,   ry: 0,   rw: 0.5, rh: 0.5 }
        case "tr":             return { rx: 0.5, ry: 0,   rw: 0.5, rh: 0.5 }
        case "bl":             return { rx: 0,   ry: 0.5, rw: 0.5, rh: 0.5 }
        case "br":             return { rx: 0.5, ry: 0.5, rw: 0.5, rh: 0.5 }
        case "thirdLeft":       return { rx: 0,   ry: 0, rw: 1/3, rh: 1 }
        case "thirdCenter":     return { rx: 1/3, ry: 0, rw: 1/3, rh: 1 }
        case "thirdRight":      return { rx: 2/3, ry: 0, rw: 1/3, rh: 1 }
        case "twoThirdsLeft":   return { rx: 0,   ry: 0, rw: 2/3, rh: 1 }
        case "twoThirdsRight":  return { rx: 1/3, ry: 0, rw: 2/3, rh: 1 }
        case "almostMax":       return { rx: 0.05, ry: 0.05, rw: 0.9, rh: 0.9 }
        default:                return false
    }
}

HF_CenterActiveWindow(hwnd, L, T, R, B) {
    WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
    aw := R - L, ah := B - T
    nx := L + (aw - w) // 2
    ny := T + (ah - h) // 2
    try WinRestore("ahk_id " hwnd)
    WinMove nx, ny, w, h, "ahk_id " hwnd
}

HF_Notify(message) {
    g := Gui("+AlwaysOnTop +ToolWindow -Caption")
    g.SetFont("s11")
    g.AddText("w260 Center", message)
    g.Show("x0 y0 NoActivate")
    SetTimer(() => (g.Hide(), g.Destroy()), -1200)
}

HF_Log(message) {
    dir := A_AppData "\HyperForge"
    if !DirExist(dir)
        DirCreate(dir)
    FileAppend(FormatTime() " " message "`n", dir "\scripts.log", "UTF-8")
}

HF_ClipboardGet() {
    return A_Clipboard
}

HF_ClipboardSet(text) {
    A_Clipboard := text
}

HF_PasteText(text) {
    A_Clipboard := text
    Sleep 50
    Send "^v"
}

HF_PressKey(chord) {
    Send chord
}

HF_LaunchApp(pathOrExe) {
    exeOnly := pathOrExe
    if RegExMatch(pathOrExe, 'i)^("[^"]+"|[^ ]+\.exe)', &m)
        exeOnly := Trim(m[1], '"')
    SplitPath exeOnly, &exeFile
    if (exeFile = "") {
        Run pathOrExe
        return
    }
    pid := ProcessExist(exeFile)
    if (pid = 0) {
        Run pathOrExe
        return
    }
    SetTitleMatchMode 2
    DetectHiddenWindows false
    if WinActive("ahk_pid " pid)
        WinMinimize "ahk_pid " pid
    else if WinExist("ahk_pid " pid)
        WinActivate "ahk_pid " pid
}

HF_RunShortcut(name) {
    dir := A_ScriptDir "\..\shortcuts"
    ps1 := dir "\" name ".ps1"
    if !FileExist(ps1) {
        HF_Notify('No shortcut "' name '" — add ' ps1)
        return
    }
    Run 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' ps1 '"'
}

HF_Sleep(ms) {
    Sleep Max(0, ms)
}

HF_UIASelectorPairs(raw) {
    pairs := []
    raw := Trim(raw)
    if (raw = "")
        return pairs
    Loop Parse, raw, ";" {
        part := Trim(A_LoopField)
        if (part = "")
            continue
        p := InStr(part, "=")
        if (p <= 1)
            continue
        key := StrLower(Trim(SubStr(part, 1, p - 1)))
        val := Trim(SubStr(part, p + 1))
        if (key = "" || val = "")
            continue
        pairs.Push({ key: key, val: val })
    }
    return pairs
}

HF_UIASingleQuoted(text) {
    return "'" StrReplace(text, "'", "''") "'"
}

HF_UIASelectorExpression(raw, curVar := "$cur") {
    props := Map(
        "automationid", "AutomationId",
        "name", "Name",
        "classname", "ClassName",
        "controltype", "ControlType.ProgrammaticName"
    )
    pairs := HF_UIASelectorPairs(raw)
    if !pairs.Length
        return "$true"
    checks := []
    for pair in pairs {
        if !props.Has(pair.key)
            continue
        if (pair.key = "controltype")
            checks.Push("((" curVar ".ControlType) -and (" curVar ".ControlType.ProgrammaticName -eq " HF_UIASingleQuoted(pair.val) "))")
        else
            checks.Push("(" curVar "." props[pair.key] " -eq " HF_UIASingleQuoted(pair.val) ")")
    }
    if !checks.Length
        return "$true"
    expr := checks[1]
    i := 2
    while (i <= checks.Length) {
        expr .= " -and " checks[i]
        i++
    }
    return expr
}

HF_UIABuildWebActionSource(processName, windowTitle, inputSelector, submitSelector, text) {
    processName := Trim(processName)
    if (processName = "")
        processName := "chrome"
    processName := RegExReplace(processName, "i)\.exe$", "")
    inputExpr := HF_UIASelectorExpression(inputSelector)
    submitExpr := HF_UIASelectorExpression(submitSelector)

    ps := "$ErrorActionPreference = 'Stop'`n"
    ps .= "Add-Type -AssemblyName UIAutomationClient`n"
    ps .= "Add-Type -AssemblyName UIAutomationTypes`n`n"
    ps .= "$hfProc = " HF_UIASingleQuoted(processName) "`n"
    ps .= "$hfTitle = " HF_UIASingleQuoted(Trim(windowTitle)) "`n"
    ps .= "$hfText = " HF_UIASingleQuoted(text) "`n"
    ps .= "$hfInputExpr = { param($cur) " inputExpr " }`n"
    ps .= "$hfSubmitExpr = { param($cur) " submitExpr " }`n`n"
    ps .= "$procs = Get-Process -Name $hfProc -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }`n"
    ps .= "if ($hfTitle -ne '') { $procs = $procs | Where-Object { $_.MainWindowTitle -like ('*' + $hfTitle + '*') } }`n"
    ps .= "$proc = $procs | Select-Object -First 1`n"
    ps .= "if (-not $proc) { exit 2 }`n"
    ps .= "$root = [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$proc.MainWindowHandle)`n"
    ps .= "if (-not $root) { exit 3 }`n"
    ps .= "$all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)`n"
    ps .= "$input = $null`n"
    ps .= "foreach ($el in $all) { $cur = $el.Current; if (& $hfInputExpr $cur) { $input = $el; break } }`n"
    ps .= "if (-not $input) { exit 4 }`n"
    ps .= "try { $vp = $input.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); if ($vp) { $vp.SetValue($hfText) } else { exit 5 } } catch { exit 5 }`n"
    ps .= "try { $input.SetFocus() } catch {}`n"
    ps .= "'ok'`n"
    return ps
}

HF_UIARunPowerShell(command) {
    code := RunWait(command, , "Hide")
    return {
        code: code,
        out: "",
        err: ""
    }
}

HF_UIAResolveProcessExe(processName) {
    candidate := Trim(processName)
    if (candidate = "")
        candidate := "chrome.exe"
    if RegExMatch(candidate, 'i)^\s*("[^"]+\.exe"|[^ ]+\.exe)', &m)
        candidate := Trim(m[1], '"')
    SplitPath candidate, &exe
    return (exe != "") ? exe : candidate
}

HF_UIAForceForeground(hwnd) {
    if !hwnd
        return false
    try WinShow("ahk_id " hwnd)
    try WinRestore("ahk_id " hwnd)

    fg := DllCall("user32\GetForegroundWindow", "ptr")
    curTid := DllCall("kernel32\GetCurrentThreadId", "uint")
    fgTid := fg ? DllCall("user32\GetWindowThreadProcessId", "ptr", fg, "uint*", 0, "uint") : 0
    tgtTid := DllCall("user32\GetWindowThreadProcessId", "ptr", hwnd, "uint*", 0, "uint")

    attachedFg := false
    attachedTgt := false
    if (fgTid && fgTid != curTid)
        attachedFg := DllCall("user32\AttachThreadInput", "uint", curTid, "uint", fgTid, "int", 1)
    if (tgtTid && tgtTid != curTid && tgtTid != fgTid)
        attachedTgt := DllCall("user32\AttachThreadInput", "uint", curTid, "uint", tgtTid, "int", 1)

    DllCall("user32\AllowSetForegroundWindow", "uint", 0xFFFFFFFF)
    try SendEvent("{Alt down}{Alt up}")
    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", -1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x0043)
    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", -2, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x0043)

    DllCall("user32\BringWindowToTop", "ptr", hwnd)
    DllCall("user32\SetForegroundWindow", "ptr", hwnd)
    DllCall("user32\SetActiveWindow", "ptr", hwnd)
    try WinActivate("ahk_id " hwnd)

    if attachedTgt
        DllCall("user32\AttachThreadInput", "uint", curTid, "uint", tgtTid, "int", 0)
    if attachedFg
        DllCall("user32\AttachThreadInput", "uint", curTid, "uint", fgTid, "int", 0)

    Sleep 50
    return WinActive("ahk_id " hwnd) ? true : false
}

HF_UIAFocusProcessWindow(processName, timeoutMs := 2500) {
    procExe := HF_UIAResolveProcessExe(processName)
    hwnd := 0
    deadline := A_TickCount + Max(0, timeoutMs)
    while (A_TickCount <= deadline) {
        wins := WinGetList("ahk_exe " procExe)
        hwnd := 0
        for id in wins {
            title := ""
            cls := ""
            mm := 0
            try title := WinGetTitle("ahk_id " id)
            try cls := WinGetClass("ahk_id " id)
            try mm := WinGetMinMax("ahk_id " id)
            if (Trim(title) != "" && cls = "Chrome_WidgetWin_1") {
                hwnd := id
                break
            }
        }
        if !hwnd {
            for id in wins {
                hwnd := id
                break
            }
        }
        if hwnd
            break
        Sleep(50)
    }
    if !hwnd
        return false
    try WinShow("ahk_id " hwnd)
    try WinRestore("ahk_id " hwnd)

    loop 3 {
        try WinActivate("ahk_id " hwnd)
        try WinWaitActive("ahk_id " hwnd, , 1)
        if WinActive("ahk_id " hwnd)
            return true
        try {
            pid := WinGetPID("ahk_id " hwnd)
            if pid {
                sh := ComObject("WScript.Shell")
                sh.AppActivate(pid)
            }
        }
        Sleep 80
        if HF_UIAForceForeground(hwnd)
            return true
    }
    return false
}

HF_UIAFocusPidWindow(pid, timeoutMs := 2500) {
    if !pid
        return false
    hwnd := 0
    deadline := A_TickCount + Max(0, timeoutMs)
    while (A_TickCount <= deadline) {
        wins := WinGetList("ahk_pid " pid)
        hwnd := 0
        for id in wins {
            cls := ""
            try cls := WinGetClass("ahk_id " id)
            if (cls = "Chrome_WidgetWin_1") {
                hwnd := id
                break
            }
        }
        if (!hwnd && wins.Length)
            hwnd := wins[1]
        if hwnd
            break
        Sleep(50)
    }
    return hwnd ? HF_UIAForceForeground(hwnd) : false
}

HF_UIAClipboardToWebAction(url, processName, windowTitle, inputSelector, submitSelector := "", delayMs := 1200) {
    text := Trim(HF_ClipboardGet())
    if (text = "") {
        HF_Notify("Clipboard is empty")
        return false
    }
    if (url != "")
        Run url
    focused := HF_UIAFocusProcessWindow(processName, 2500)
    if (!focused && url != "") {
        exe := HF_UIAResolveProcessExe(processName)
        newPid := 0
        try Run '"' exe '" --new-window "' url '"', , , &newPid
        if newPid
            focused := HF_UIAFocusPidWindow(newPid, 2500)
        if !focused
            focused := HF_UIAFocusProcessWindow(processName, 2500)
    }
    Sleep Max(0, delayMs)
    HF_UIAFocusProcessWindow(processName, 1000)

    ps1 := A_Temp "\\hf-script-uia-web-action.ps1"
    try FileDelete(ps1)
    try FileAppend(HF_UIABuildWebActionSource(processName, windowTitle, inputSelector, submitSelector, text), ps1, "UTF-8")

    cmd := 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' ps1 '"'
    result := HF_UIARunPowerShell(cmd)
    if (result.code != 0) {
        HF_Notify("UIA action failed (" result.code ")")
        return false
    }
    if (Trim(submitSelector) != "") {
        HF_UIAFocusProcessWindow(processName, 1000)
        Sleep 150
        Send "^a"
        Sleep 50
        Send "^v"
        Sleep 250
        Send "{Enter}"
    }
    HF_Notify("UIA action sent")
    return true
}
