; Window.ahk — snaps, undo, next monitor, always-on-top, minimize, tile-all.
; Positions are the visible frame. DWM's invisible resize border is added back
; so a half-snap sits flush with the work area instead of leaving a shadow gap.

global HF_UndoStack := []
global HF_UndoMax := 8
global HF_MoveDiagEnabled := false
global HF_MonitorSizeCache := Map()

RegisterWindowHotkeys() {
    global HF_MoveDiagEnabled
    HF_MoveDiagEnabled := HFConfig.GetBool("general.move_diag", false)
    Hotkey "^+Space", (*) => ToggleAlwaysOnTop()
    ; Off by default: XButton1 is the mouse Back button. Hyper+B still minimizes.
    if HFConfig.GetBool("general.xbutton1_minimize", false)
        Hotkey "*XButton1", (*) => MinimizeActive()

    BindHyper("Left", (*) => SnapActive(0, 0, 0.5, 1))
    BindHyper("Right", (*) => SnapActive(0.5, 0, 0.5, 1))
    BindHyper("Up", (*) => SnapActive(0, 0, 1, 0.5))
    BindHyper("Down", (*) => SnapActive(0, 0.5, 1, 0.5))
    BindHyper("Enter", (*) => MaximizeActive())
    ; Top-row quarters (macOS main keyboard 7/8/9/0): TL TR BL BR
    BindHyper("7", (*) => SnapActive(0, 0, 0.5, 0.5))
    BindHyper("8", (*) => SnapActive(0.5, 0, 0.5, 0.5))
    BindHyper("9", (*) => SnapActive(0, 0.5, 0.5, 0.5))
    BindHyper("0", (*) => SnapActive(0.5, 0.5, 0.5, 0.5))
    BindHyper("6", (*) => TileAllVisible())
    ; Numpad spatial pad:
    ;   7 TL    8 Top    9 TR
    ;   4 Left  5 Max    6 Right
    ;   1 BL    2 Bot    3 BR
    ;   0 Center
    BindHyper("Numpad7", (*) => SnapActive(0, 0, 0.5, 0.5))
    BindHyper("Numpad8", (*) => SnapActive(0, 0, 1, 0.5))
    BindHyper("Numpad9", (*) => SnapActive(0.5, 0, 0.5, 0.5))
    BindHyper("Numpad4", (*) => SnapActive(0, 0, 0.5, 1))
    BindHyper("Numpad5", (*) => MaximizeActive())
    BindHyper("Numpad6", (*) => SnapActive(0.5, 0, 0.5, 1))
    BindHyper("Numpad1", (*) => SnapActive(0, 0.5, 0.5, 0.5))
    BindHyper("Numpad2", (*) => SnapActive(0, 0.5, 1, 0.5))
    BindHyper("Numpad3", (*) => SnapActive(0.5, 0.5, 0.5, 0.5))
    BindHyper("Numpad0", (*) => CenterActive())
    BindHyper(".", (*) => CenterActive())
    ; Thirds / two-thirds / almost-max. Shift is already part of Hyper, so the
    ; 2/3 and almost-max chords are i / o / u rather than a Shift variant.
    BindHyper("-", (*) => SnapThird(0))
    BindHyper("=", (*) => SnapThird(2))
    BindHyper("\", (*) => SnapThird(1))
    BindHyper("i", (*) => SnapTwoThirds(true))
    BindHyper("o", (*) => SnapTwoThirds(false))
    BindHyper("u", (*) => AlmostMaximize())
    BindHyper("a", (*) => ToggleAlwaysOnTop())
    BindHyper("b", (*) => MinimizeActive())
    BindHyper("z", (*) => UndoSnap())
    BindHyper("]", (*) => MoveActiveToMonitor(1))
    BindHyper("[", (*) => MoveActiveToMonitor(-1))
}

MoveDiagLog(line) {
    global HF_MoveDiagEnabled
    if !HF_MoveDiagEnabled
        return
    try {
        file := A_Temp "\hyperforge-move-diag.log"
        FileAppend(FormatTime(, "yyyy-MM-dd HH:mm:ss") " " line "`n", file, "UTF-8")
    }
}

MinimizeActive(*) {
    try WinMinimize("A")
}

CloseActive(*) {
    try WinClose("A")
}

ToggleAlwaysOnTop(*) {
    static WS_EX_TOPMOST := 0x8
    try {
        WinSetAlwaysOnTop -1, "A"
        if WinGetExStyle("A") & WS_EX_TOPMOST
            ShowMsg("Always on top ON")
        else
            ShowMsg("Always on top OFF")
    }
}

; Newest batch at the end. Each batch is an array of placement maps.
; One snap is a batch of one; tile-all is a batch of every window it moved.
UndoPush(stack, batch, max := 8) {
    stack.Push(batch)
    while stack.Length > max
        stack.RemoveAt(1)
    return stack
}

CaptureWindowPlacement(hwnd) {
    state := 0
    try state := WinGetMinMax("ahk_id " hwnd)
    WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
    return { hwnd: hwnd, x: x, y: y, w: w, h: h, state: state }
}

RememberWindow(hwnd) {
    global HF_UndoStack, HF_UndoMax
    try UndoPush(HF_UndoStack, [CaptureWindowPlacement(hwnd)], HF_UndoMax)
}

RememberWindows(placements) {
    global HF_UndoStack, HF_UndoMax
    if placements.Length
        UndoPush(HF_UndoStack, placements, HF_UndoMax)
}

RestorePlacement(entry) {
    if !WinExist("ahk_id " entry.hwnd)
        return false
    try {
        if (entry.state = 1) {
            WinRestore("ahk_id " entry.hwnd)
            WinGetPos(&x, &y, &w, &h, "ahk_id " entry.hwnd)
            WinMove entry.x + (entry.w - w) // 2, entry.y + (entry.h - h) // 2, , , "ahk_id " entry.hwnd
            WinMaximize("ahk_id " entry.hwnd)
        } else if (entry.state = -1)
            WinMinimize("ahk_id " entry.hwnd)
        else {
            if (WinGetMinMax("ahk_id " entry.hwnd) != 0)
                WinRestore("ahk_id " entry.hwnd)
            WinMove entry.x, entry.y, entry.w, entry.h, "ahk_id " entry.hwnd
        }
        return true
    } catch {
        return false
    }
}

UndoSnap(*) {
    global HF_UndoStack
    if !HF_UndoStack.Length {
        ShowMsg("Nothing to undo")
        return
    }
    batch := HF_UndoStack.Pop()
    restored := 0
    for entry in batch {
        if RestorePlacement(entry)
            restored++
    }
    if !restored
        ShowMsg("Nothing to undo")
    else if (batch.Length > 1)
        ShowMsg("Undo tile layout")
    else
        ShowMsg("Undo snap")
}

TileAllVisible(*) {
    active := WinExist("A")
    if !active {
        ShowMsg("No window")
        return
    }
    mon := GetWindowWorkArea(active, &L, &T, &R, &B)
    aw := R - L, ah := B - T
    if (aw < 50 || ah < 50)
        return

    wins := []
    for hwnd in WinGetList() {
        try {
            if !WinExist("ahk_id " hwnd)
                continue
            if (WinGetMinMax("ahk_id " hwnd) = -1)
                continue
            title := WinGetTitle("ahk_id " hwnd)
            if (title = "")
                continue
            class := WinGetClass("ahk_id " hwnd)
            if (class = "Progman" || class = "WorkerW" || class = "Shell_TrayWnd"
                || class = "Shell_SecondaryTrayWnd" || class = "Windows.UI.Core.CoreWindow")
                continue
            style := WinGetStyle("ahk_id " hwnd)
            if !(style & 0xC00000)  ; WS_CAPTION
                continue
            hwndMon := GetWindowWorkArea(hwnd, &wl, &wt, &wr, &wb)
            if (hwndMon != mon)
                continue
            wins.Push(hwnd)
        }
    }
    n := wins.Length
    if (n < 1) {
        ShowMsg("Nothing to tile")
        return
    }

    placements := []
    for hwnd in wins {
        try placements.Push(CaptureWindowPlacement(hwnd))
    }
    RememberWindows(placements)

    cols := Ceil(Sqrt(n))
    rows := Ceil(n / cols)
    cellW := aw // cols
    cellH := ah // rows
    for i, hwnd in wins {
        idx := i - 1
        col := Mod(idx, cols)
        row := idx // cols
        nx := L + col * cellW
        ny := T + row * cellH
        MoveWindowVisible(hwnd, nx, ny, cellW, cellH)
    }
    ShowMsg("Tiled " n " windows")
}

MaximizeActive(*) {
    hwnd := WinExist("A")
    if !hwnd
        return
    RememberWindow(hwnd)
    try WinMaximize("ahk_id " hwnd)
}

SnapActive(rx, ry, rw, rh) {
    hwnd := WinExist("A")
    if !hwnd
        return
    RememberWindow(hwnd)
    GetWindowWorkArea(hwnd, &L, &T, &R, &B)
    w := R - L, h := B - T
    MoveWindowVisible(hwnd, L + Round(w * rx), T + Round(h * ry), Round(w * rw), Round(h * rh))
}

SnapThird(column) {
    col := Max(0, Min(2, column))
    SnapActive(col / 3, 0, 1 / 3, 1)
    labels := ["Left third", "Center third", "Right third"]
    ShowMsg(labels[col + 1])
}

SnapTwoThirds(leading) {
    if leading {
        SnapActive(0, 0, 2 / 3, 1)
        ShowMsg("Left two-thirds")
    } else {
        SnapActive(1 / 3, 0, 2 / 3, 1)
        ShowMsg("Right two-thirds")
    }
}

AlmostMaximize(inset := 0.05) {
    m := Max(0.02, Min(0.2, inset))
    SnapActive(m, m, 1 - 2 * m, 1 - 2 * m)
    ShowMsg("Almost maximize (" Round((1 - 2 * m) * 100) "% centered)")
}

CenterActive() {
    hwnd := WinExist("A")
    if !hwnd
        return
    RememberWindow(hwnd)
    try if (WinGetMinMax("ahk_id " hwnd) != 0) {
        WinRestore("ahk_id " hwnd)
        Sleep 30
    }
    WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
    m := WindowFrameMargins(hwnd)
    visW := Max(40, w - m.l - m.r)
    visH := Max(40, h - m.t - m.b)
    GetWindowWorkArea(hwnd, &L, &T, &R, &B)
    aw := R - L, ah := B - T
    MoveWindowVisible(hwnd, L + (aw - visW) // 2, T + (ah - visH) // 2, visW, visH)
    ShowMsg("Centered")
}

; margins.l/t/r/b: how far the Win32 window rect extends past the visible frame.
; Positive left means the window rect starts that many pixels left of the visible edge.
FrameMarginsFromRects(wx, wy, ww, wh, vl, vt, vr, vb) {
    return { l: vl - wx, t: vt - wy, r: (wx + ww) - vr, b: (wy + wh) - vb }
}

VisibleMoveRect(x, y, w, h, m) {
    return { x: x - m.l, y: y - m.t, w: w + m.l + m.r, h: h + m.t + m.b }
}

ClampFrameMargin(v) {
    if (v < -40 || v > 80)
        return 0
    return v
}

WindowFrameMargins(hwnd) {
    zero := { l: 0, t: 0, r: 0, b: 0 }
    try {
        WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " hwnd)
        buf := Buffer(16, 0)
        ; DWMWA_EXTENDED_FRAME_BOUNDS = 9. Same coordinate space as WinGetPos
        ; because AHK v2 is per-monitor DPI aware.
        hr := DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd, "int", 9, "ptr", buf, "uint", 16, "int")
        if (hr != 0)
            return zero
        m := FrameMarginsFromRects(wx, wy, ww, wh, NumGet(buf, 0, "Int"), NumGet(buf, 4, "Int"), NumGet(buf, 8, "Int"), NumGet(buf, 12, "Int"))
        return {
            l: ClampFrameMargin(m.l),
            t: ClampFrameMargin(m.t),
            r: ClampFrameMargin(m.r),
            b: ClampFrameMargin(m.b)
        }
    } catch {
        return zero
    }
}

; x,y,w,h are the visible rectangle we want on screen.
MoveWindowVisible(hwnd, x, y, w, h) {
    if (w < 40 || h < 40)
        return false
    try {
        if (WinGetMinMax("ahk_id " hwnd) != 0) {
            WinRestore("ahk_id " hwnd)
            Sleep 30
        }
    } catch {
        ShowMsg("Can't move this window")
        return false
    }
    rect := VisibleMoveRect(x, y, w, h, WindowFrameMargins(hwnd))
    try WinMove rect.x, rect.y, rect.w, rect.h, "ahk_id " hwnd
    catch {
        ShowMsg("Can't move this window")
        return false
    }
    return true
}

MoveWindowStable(hwnd, x, y, w, h, attempts := 3) {
    loop attempts {
        try WinRestore("ahk_id " hwnd)
        Sleep 15
        try WinMove x, y, w, h, "ahk_id " hwnd
        Sleep 20
        try WinGetPos(&ax, &ay, &aw, &ah, "ahk_id " hwnd)
        if (Abs(ax - x) <= 3 && Abs(ay - y) <= 3 && Abs(aw - w) <= 3 && Abs(ah - h) <= 3)
            return true
    }
    return false
}

GetWindowWorkArea(hwnd, &L, &T, &R, &B) {
    primary := MonitorGetPrimary()
    MonitorGetWorkArea(primary, &L, &T, &R, &B)
    try {
        WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " hwnd)
        cx := wx + ww // 2, cy := wy + wh // 2
        Loop MonitorGetCount() {
            MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
            if (cx >= l && cx < r && cy >= t && cy < b) {
                L := l, T := t, R := r, B := b
                return A_Index
            }
        }
    }
    return primary
}

MonitorRelativePosition(rect, area) {
    spaceX := area.r - area.l - rect.w, spaceY := area.b - area.t - rect.h
    return { x: spaceX > 0 ? Max(0, Min(1, (rect.x - area.l) / spaceX)) : 0.5,
        y: spaceY > 0 ? Max(0, Min(1, (rect.y - area.t) / spaceY)) : 0.5 }
}

MonitorMoveRect(x, y, w, h, src, dst, scale := 1, desiredW := 0, desiredH := 0, position := 0) {
    dstW := Max(dst.r - dst.l, 1), dstH := Max(dst.b - dst.t, 1)
    idealW := (desiredW > 0 ? desiredW : w) * scale
    idealH := (desiredH > 0 ? desiredH : h) * scale
    fit := Min(1, dstW / idealW, dstH / idealH)
    newW := Min(dstW, Max(40, Round(idealW * fit)))
    newH := Min(dstH, Max(40, Round(idealH * fit)))
    if !IsObject(position)
        position := MonitorRelativePosition({ x: x, y: y, w: w, h: h }, src)
    nx := dst.l + Round(position.x * Max(dstW - newW, 0))
    ny := dst.t + Round(position.y * Max(dstH - newH, 0))
    return { x: Max(dst.l, Min(nx, dst.r - newW)), y: Max(dst.t, Min(ny, dst.b - newH)), w: newW, h: newH, fitted: fit < 1 }
}

MonitorEffectiveDpi(index) {
    MonitorGet(index, &l, &t, &r, &b)
    point := Buffer(8)
    NumPut("int", l + (r - l) // 2, "int", t + (b - t) // 2, point)
    monitor := DllCall("user32\MonitorFromPoint", "int64", NumGet(point, 0, "int64"), "uint", 2, "ptr")
    dpiX := 0, dpiY := 0
    hr := DllCall("shcore\GetDpiForMonitor", "ptr", monitor, "int", 0, "uint*", &dpiX, "uint*", &dpiY, "int")
    if (hr != 0 || !dpiX)
        throw Error("Can't determine monitor scaling",, hr)
    return dpiX
}

WindowVisibleRect(hwnd) {
    WinGetPos(&x, &y, &w, &h, "ahk_id " hwnd)
    m := WindowFrameMargins(hwnd)
    return { x: x + m.l, y: y + m.t, w: Max(40, w - m.l - m.r), h: Max(40, h - m.t - m.b) }
}

WindowVisibleSize(hwnd) {
    return WindowVisibleRect(hwnd)
}

MonitorSizePreference(hwnd, monitor, dpi, rect, area) {
    global HF_MonitorSizeCache
    position := MonitorRelativePosition(rect, area)
    if HF_MonitorSizeCache.Has(hwnd) {
        saved := HF_MonitorSizeCache[hwnd]
        if (saved.pid = WinGetPID("ahk_id " hwnd) && saved.monitor = monitor && saved.dpi = dpi
            && Abs(saved.w - rect.w) <= 5 && Abs(saved.h - rect.h) <= 5) {
            if (Abs(saved.x - rect.x) <= 5)
                position.x := saved.position.x
            if (Abs(saved.y - rect.y) <= 5)
                position.y := saved.position.y
            return { w: saved.idealW, h: saved.idealH, position: position }
        }
        HF_MonitorSizeCache.Delete(hwnd)
    }
    return { w: rect.w * 96 / dpi, h: rect.h * 96 / dpi, position: position }
}

RememberMonitorSize(hwnd, monitor, dpi, ideal) {
    global HF_MonitorSizeCache
    if HF_MonitorSizeCache.Has(hwnd)
        HF_MonitorSizeCache.Delete(hwnd)
    rect := WindowVisibleRect(hwnd)
    while HF_MonitorSizeCache.Count >= 32 {
        for key in HF_MonitorSizeCache {
            HF_MonitorSizeCache.Delete(key)
            break
        }
    }
    HF_MonitorSizeCache[hwnd] := { pid: WinGetPID("ahk_id " hwnd), monitor: monitor, dpi: dpi,
        x: rect.x, y: rect.y, w: rect.w, h: rect.h, idealW: ideal.w, idealH: ideal.h, position: ideal.position }
}

WithWindowHidden(hwnd, operation) {
    detectHidden := A_DetectHiddenWindows
    savedCritical := A_IsCritical
    Critical("On")
    try {
        WinHide("ahk_id " hwnd)
        try {
            DetectHiddenWindows(true)
            return operation.Call()
        } finally {
            try {
                WinShow("ahk_id " hwnd)
                WinActivate("ahk_id " hwnd)
            } finally {
                DetectHiddenWindows(detectHidden)
            }
        }
    } finally {
        Critical(savedCritical)
    }
}

MoveActiveToMonitor(delta) {
    hwnd := WinExist("A")
    if !hwnd
        return
    title := ""
    exe := ""
    class := ""
    try title := WinGetTitle("ahk_id " hwnd)
    try exe := WinGetProcessName("ahk_id " hwnd)
    try class := WinGetClass("ahk_id " hwnd)
    count := MonitorGetCount()
    if (count < 2) {
        ShowMsg("One monitor only")
        return
    }
    RememberWindow(hwnd)
    wasMax := false
    try wasMax := (WinGetMinMax("ahk_id " hwnd) = 1)
    cur := GetWindowWorkArea(hwnd, &L, &T, &R, &B)
    next := cur + delta
    if (next > count)
        next := 1
    if (next < 1)
        next := count
    MonitorGetWorkArea(next, &nl, &nt, &nr, &nb)
    MoveDiagLog("begin hwnd=" hwnd " exe=" exe " class=" class " title=" title)
    MoveDiagLog("mon cur=" cur " next=" next " src=" L "," T "," R "," B " dst=" nl "," nt "," nr "," nb)
    MonitorGet(cur, &sl, &st, , )
    MonitorGet(next, &dl, &dt, , )
    src := { l: L, t: T, r: R, b: B, ox: L - sl, oy: T - st }
    dst := { l: nl, t: nt, r: nr, b: nb, ox: nl - dl, oy: nt - dt }
    try {
        srcDpi := MonitorEffectiveDpi(cur), dstDpi := MonitorEffectiveDpi(next)
        margins := WindowFrameMargins(hwnd)
        if (wasMax && HF_MonitorSizeCache.Has(hwnd))
            HF_MonitorSizeCache.Delete(hwnd)
        ideal := wasMax ? 0 : MonitorSizePreference(hwnd, cur, srcDpi, WindowVisibleRect(hwnd), src)
        result := WithWindowHidden(hwnd, () => MoveWindowToWorkArea(hwnd, wasMax, src, dst, margins, srcDpi, dstDpi, ideal))
        if result {
            if !wasMax
                RememberMonitorSize(hwnd, next, dstDpi, ideal)
            ShowMsg("Monitor " next "/" count)
        }
    } catch as e {
        ShowMsg("Can't move this window: " e.Message)
    }
}

MoveWindowToWorkArea(hwnd, wasMax, src, dst, margins, srcDpi, dstDpi, ideal) {
    if wasMax
        return MoveHiddenMaximizedWindow(hwnd, src, dst, margins, dstDpi / srcDpi)
    WinGetPos(&wx, &wy, &ww, &wh, "ahk_id " hwnd)
    m := margins
    visX := wx + m.l, visY := wy + m.t
    visW := Max(40, ww - m.l - m.r), visH := Max(40, wh - m.t - m.b)
    target := MonitorMoveRect(visX, visY, visW, visH, src, dst, dstDpi / 96, ideal.w, ideal.h, ideal.position)
    MoveDiagLog("calc vis=" visX "," visY "," visW "," visH " -> " target.x "," target.y "," target.w "," target.h)

    if !MoveWindowVisible(hwnd, target.x, target.y, target.w, target.h)
        return false
    ; Moving across DPI boundaries can change the frame margins and trigger a resize.
    Sleep 50
    if !MoveWindowVisible(hwnd, target.x, target.y, target.w, target.h)
        return false
    WinGetPos(&ax, &ay, &aw, &ah, "ahk_id " hwnd)
    MoveDiagLog("end x=" ax " y=" ay " w=" aw " h=" ah)
    return target
}

MoveHiddenMaximizedWindow(hwnd, src, dst, margins, scale) {
    ; Restore/maximize would show a hidden window. Update its normal placement and
    ; maximized rectangle directly, retaining WS_MAXIMIZE until it is shown again.
    placement := Buffer(44, 0)
    NumPut("uint", 44, placement, 0)
    if !DllCall("user32\GetWindowPlacement", "ptr", hwnd, "ptr", placement)
        throw OSError()
    ; WINDOWPLACEMENT uses workspace coordinates except for tool windows.
    toolWindow := WinGetExStyle("ahk_id " hwnd) & 0x80
    sx := toolWindow ? 0 : src.ox, sy := toolWindow ? 0 : src.oy
    dx := toolWindow ? 0 : dst.ox, dy := toolWindow ? 0 : dst.oy
    x := NumGet(placement, 28, "int") + sx
    y := NumGet(placement, 32, "int") + sy
    w := NumGet(placement, 36, "int") + sx - x
    h := NumGet(placement, 40, "int") + sy - y
    normal := MonitorMoveRect(x, y, w, h, src, dst, scale)
    NumPut("uint", 0, placement, 8)
    NumPut("int", normal.x - dx, "int", normal.y - dy,
        "int", normal.x + normal.w - dx, "int", normal.y + normal.h - dy, placement, 28)
    if !DllCall("user32\SetWindowPlacement", "ptr", hwnd, "ptr", placement)
        throw OSError()
    rect := VisibleMoveRect(dst.l, dst.t, dst.r - dst.l, dst.b - dst.t, margins)
    WinMove(rect.x, rect.y, rect.w, rect.h, "ahk_id " hwnd)
    Sleep 50
    rect := VisibleMoveRect(dst.l, dst.t, dst.r - dst.l, dst.b - dst.t, WindowFrameMargins(hwnd))
    WinMove(rect.x, rect.y, rect.w, rect.h, "ahk_id " hwnd)
    return true
}
