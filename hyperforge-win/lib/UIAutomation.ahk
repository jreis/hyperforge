; UIAutomation.ahk — Hyper + ' → inspect UI Automation tree under cursor.  
global HF_UiInspectGui := 0
global HF_UiInspectTree := 0
global HF_UiInspectDetails := 0
global HF_UiInspectCopyBtn := 0
global HF_UiInspectNodeByTvId := Map()
global HF_UiInspectSelectedTvId := 0

RegisterUIAutomationHotkeys() {
    BindHyper("'", (*) => OpenUiInspectorTree(), "send")
    BindHyper(",", (*) => CopyFocusedUiText(), "send")
}

OpenUiInspectorTree(*) {
    ps1 := A_Temp "\\hf-uia-inspect.ps1"
    try FileDelete(ps1)
    try FileAppend(UiInspectTreePowerShellSource(), ps1, "UTF-8")

    cmd := BuildUiInspectPowerShellCommand(ps1)
    result := RunPowerShellCapture(cmd)
    if (result.code != 0 || Trim(result.out) = "") {
        detail := ""
        if (Trim(result.err) != "")
            detail := Trim(StrSplit(Trim(result.err), "`n")[1], "`r`n`t ")
        else if (Trim(result.out) != "")
            detail := Trim(StrSplit(Trim(result.out), "`n")[1], "`r`n`t ")
        msg := "UI inspect failed"
        if (result.code != 0)
            msg .= " (" result.code ")"
        if (detail != "")
            msg .= ": " detail
        ShowMsg(msg)
        return
    }

    count := ShowUiInspectorTree(result.out)
    if (count <= 0) {
        ShowMsg("UI inspect failed: no controls")
        return
    }
    ShowMsg("UI inspector loaded: " count " controls")
}

ShowUiInspectorTree(rawText) {
    global HF_UiInspectGui, HF_UiInspectTree, HF_UiInspectDetails, HF_UiInspectCopyBtn, HF_UiInspectNodeByTvId, HF_UiInspectSelectedTvId
    rows := UiInspectRowsFromText(rawText)
    if !rows.Length
        return 0

    if !IsObject(HF_UiInspectGui) {
        g := Gui("+Resize +MinSize640x420", "UI Automation Inspector")
        g.MarginX := 10
        g.MarginY := 10
        tv := g.AddTreeView("x10 y10 w560 h620")
        details := g.AddEdit("x580 y10 w390 h584 ReadOnly Multi")
        copyBtn := g.AddButton("x580 y600 w390 h30", "Copy selected node")
        tv.OnEvent("ItemSelect", UiInspectTreeOnChange)
        copyBtn.OnEvent("Click", UiInspectCopySelectedNode)
        g.OnEvent("Size", UiInspectGuiOnSize)
        g.OnEvent("Close", UiInspectGuiOnClose)
        HF_UiInspectGui := g
        HF_UiInspectTree := tv
        HF_UiInspectDetails := details
        HF_UiInspectCopyBtn := copyBtn
    }

    tv := HF_UiInspectTree
    HF_UiInspectNodeByTvId := Map()
    HF_UiInspectSelectedTvId := 0
    tv.Opt("-Redraw")
    tv.Delete()
    idMap := Map()
    count := 0
    for row in rows {
        parentTvId := 0
        if (row.parent > 0 && idMap.Has(row.parent))
            parentTvId := idMap[row.parent]
        tvId := tv.Add(row.label, parentTvId)
        idMap[row.id] := tvId
        HF_UiInspectNodeByTvId[tvId] := row
        if (row.depth < 2)
            tv.Modify(tvId, "+Expand")
        count++
    }
    tv.Opt("+Redraw")
    if (count > 0) {
        tv.Modify(1, "Select")
        UiInspectSetDetailsByTvId(1)
    }
    HF_UiInspectGui.Show("w980 h640")
    return count
}

UiInspectRowsFromText(rawText) {
    rows := []
    lines := StrSplit(rawText, "`n")
    for line in lines {
        line := Trim(line, "`r`n`t ")
        if (line = "")
            continue
        if (line = "id`tparent`tdepth`tcontrolType`tname`tautomationId`tclass`tpid")
            continue
        cols := StrSplit(line, "`t")
        if (cols.Length < 8)
            continue
        nodeId := cols[1] + 0
        parentId := cols[2] + 0
        depth := cols[3] + 0
        ct := cols[4]
        name := cols[5]
        aid := cols[6]
        cls := cols[7]
        pid := cols[8]
        label := (ct != "" ? ct : "control")
        if (name != "")
            label .= " | " name
        if (aid != "")
            label .= " | #" aid
        if (cls != "")
            label .= " | ." cls
        if (pid != "")
            label .= " | pid " pid
        rows.Push({
            id: nodeId,
            parent: parentId,
            depth: depth,
            label: label,
            controlType: ct,
            name: name,
            automationId: aid,
            className: cls,
            processId: pid
        })
    }
    return rows
}

UiInspectGuiOnSize(g, minMax, width, height) {
    global HF_UiInspectTree, HF_UiInspectDetails, HF_UiInspectCopyBtn
    if !IsObject(HF_UiInspectTree) || !IsObject(HF_UiInspectDetails)
        return
    pad := 10
    gap := 10
    btnH := 30
    leftW := Floor((width - (pad * 2) - gap) * 0.58)
    rightW := width - (pad * 2) - gap - leftW
    if (leftW < 260)
        leftW := 260
    if (rightW < 220)
        rightW := 220
    leftX := pad
    rightX := leftX + leftW + gap
    contentTop := pad
    contentH := height - (pad * 2)
    detailsH := contentH - btnH - gap
    if (detailsH < 80)
        detailsH := 80
    HF_UiInspectTree.Move(leftX, contentTop, leftW, contentH)
    HF_UiInspectDetails.Move(rightX, contentTop, rightW, detailsH)
    if IsObject(HF_UiInspectCopyBtn)
        HF_UiInspectCopyBtn.Move(rightX, contentTop + detailsH + gap, rightW, btnH)
}

UiInspectGuiOnClose(g, *) {
    g.Hide()
}

UiInspectTreeOnChange(tv, item, *) {
    selected := item
    if (selected <= 0)
        selected := tv.GetSelection()
    UiInspectSetDetailsByTvId(selected)
}

UiInspectSetDetailsByTvId(tvId) {
    global HF_UiInspectDetails, HF_UiInspectNodeByTvId, HF_UiInspectSelectedTvId
    HF_UiInspectSelectedTvId := tvId
    if !IsObject(HF_UiInspectDetails)
        return
    if (tvId <= 0 || !IsObject(HF_UiInspectNodeByTvId) || !HF_UiInspectNodeByTvId.Has(tvId)) {
        HF_UiInspectDetails.Value := ""
        return
    }
    row := HF_UiInspectNodeByTvId[tvId]
    HF_UiInspectDetails.Value := UiInspectNodeDetailsText(row)
}

UiInspectNodeDetailsText(row) {
    out := "Node Id: " row.id
    out .= "`r`nParent Id: " row.parent
    out .= "`r`nDepth: " row.depth
    out .= "`r`nControlType: " row.controlType
    out .= "`r`nName: " row.name
    out .= "`r`nAutomationId: " row.automationId
    out .= "`r`nClassName: " row.className
    out .= "`r`nProcessId: " row.processId
    return out
}

UiInspectCopySelectedNode(*) {
    global HF_UiInspectDetails
    if !IsObject(HF_UiInspectDetails) || Trim(HF_UiInspectDetails.Value) = "" {
        ShowMsg("No UI node selected")
        return
    }
    A_Clipboard := HF_UiInspectDetails.Value
    ShowMsg("UI node details copied")
}

BuildUiInspectPowerShellCommand(scriptPath) {
    return 'powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' scriptPath '"'
}

CopyFocusedUiText(*) {
    ps1 := A_Temp "\\hf-uia-focused.ps1"
    try FileDelete(ps1)
    try FileAppend(UiFocusedTextPowerShellSource(), ps1, "UTF-8")

    cmd := BuildUiInspectPowerShellCommand(ps1)
    result := RunPowerShellCapture(cmd)
    text := Trim(result.out, "`r`n`t ")
    if (result.code != 0 || text = "") {
        ShowMsg("UI focused text unavailable")
        return
    }

    A_Clipboard := text
    ShowMsg("Focused UI text copied")
}

RunPowerShellCapture(command) {
    stamp := A_TickCount "-" A_NowUTC
    outPath := A_Temp "\\hf-uia-" stamp "-out.txt"
    errPath := A_Temp "\\hf-uia-" stamp "-err.txt"
    cmdPath := A_Temp "\\hf-uia-" stamp ".cmd"
    cmdText := "@echo off`r`n"
    cmdText .= Format('{1} 1>"{2}" 2>"{3}"`r`n', command, outPath, errPath)
    cmdText .= "exit /b %errorlevel%`r`n"
    try FileDelete(cmdPath)
    try FileAppend(cmdText, cmdPath, "CP0")
    shellCmd := A_ComSpec ' /D /Q /C "' cmdPath '"'
    rawCode := RunWait(shellCmd, , "Hide")

    outText := ""
    errText := ""
    try {
        if FileExist(outPath)
            outText := FileRead(outPath)
    }
    try {
        if FileExist(errPath)
            errText := FileRead(errPath)
    }
    try FileDelete(cmdPath)
    try FileDelete(outPath)
    try FileDelete(errPath)

    return {
        code: UiNormalizeExitCode(rawCode),
        rawCode: rawCode,
        out: outText,
        err: errText
    }
}

UiNormalizeExitCode(rawCode) {
    if (rawCode = "")
        return rawCode
    if (rawCode < 0)
        return (rawCode >> 16) & 0xFFFF
    if (Mod(rawCode, 65536) = 0 && rawCode != 0)
        return rawCode // 65536
    return rawCode
}

UiFocusedTextPowerShellSource() {
    return "$ErrorActionPreference = 'Stop'`n"
        . "Add-Type -AssemblyName UIAutomationClient`n"
        . "Add-Type -AssemblyName UIAutomationTypes`n`n"
        . "$el = [System.Windows.Automation.AutomationElement]::FocusedElement`n"
        . "if (-not $el) { exit 2 }`n`n"
        . "$text = ''`n"
        . "try {`n"
        . "    $vp = $el.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)`n"
        . "    if ($vp) { $text = $vp.Current.Value }`n"
        . "} catch {}`n`n"
        . "if ([string]::IsNullOrWhiteSpace($text)) {`n"
        . "    try {`n"
        . "        $tp = $el.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern)`n"
        . "        if ($tp) { $text = $tp.DocumentRange.GetText(-1) }`n"
        . "    } catch {}`n"
        . "}`n`n"
        . "if ([string]::IsNullOrWhiteSpace($text)) {`n"
        . "    $text = $el.Current.Name`n"
        . "}`n`n"
        . "if ([string]::IsNullOrWhiteSpace($text)) { exit 3 }`n"
        . "$text`n"
}

UiInspectTreePowerShellSource() {
    return "$ErrorActionPreference = 'Stop'`n"
        . "Add-Type -AssemblyName UIAutomationClient`n"
        . "Add-Type -AssemblyName UIAutomationTypes`n`n"
        . "$el = [System.Windows.Automation.AutomationElement]::FocusedElement`n"
        . "if (-not $el) { exit 2 }`n"
        . "$walker = [System.Windows.Automation.TreeWalker]::RawViewWalker`n"
        . "$root = $el`n"
        . "while ($true) {`n"
        . "    try { $parent = $walker.GetParent($root) } catch { $parent = $null }`n"
        . "    if (-not $parent) { break }`n"
        . "    try { $pcur = $parent.Current } catch { break }`n"
        . "    if ($pcur.ProcessId -ne $root.Current.ProcessId) { break }`n"
        . "    $root = $parent`n"
        . "    if (($pcur.ControlType) -and ($pcur.ControlType.ProgrammaticName -eq 'ControlType.Window')) { break }`n"
        . "}`n`n"
        . "$lines = New-Object System.Collections.Generic.List[string]`n"
        . "$lines.Add('id`tparent`tdepth`tcontrolType`tname`tautomationId`tclass`tpid')`n"
        . "$queue = New-Object System.Collections.Queue`n"
        . "$queue.Enqueue(@($root, 0, 0))`n"
        . "$nextId = 1`n"
        . "$maxNodes = 1200`n"
        . "while ($queue.Count -gt 0 -and $nextId -le $maxNodes) {`n"
        . "    $item = $queue.Dequeue()`n"
        . "    $node = $item[0]`n"
        . "    $parentId = [int]$item[1]`n"
        . "    $depth = [int]$item[2]`n"
        . "    $id = $nextId`n"
        . "    $nextId++`n"
        . "    $cur = $node.Current`n"
        . "    $name = if ($cur.Name) { ($cur.Name -replace '[`r`n`t]', ' ') } else { '' }`n"
        . "    $aid = if ($cur.AutomationId) { ($cur.AutomationId -replace '[`r`n`t]', ' ') } else { '' }`n"
        . "    $cls = if ($cur.ClassName) { ($cur.ClassName -replace '[`r`n`t]', ' ') } else { '' }`n"
        . "    $ct  = if ($cur.ControlType) { ($cur.ControlType.ProgrammaticName -replace '[`r`n`t]', ' ') } else { '' }`n"
        . "    $lines.Add(('{0}`t{1}`t{2}`t{3}`t{4}`t{5}`t{6}`t{7}' -f $id, $parentId, $depth, $ct, $name, $aid, $cls, $cur.ProcessId))`n"
        . "    try { $child = $walker.GetFirstChild($node) } catch { $child = $null }`n"
        . "    while ($child) {`n"
        . "        $queue.Enqueue(@($child, $id, $depth + 1))`n"
        . "        try { $child = $walker.GetNextSibling($child) } catch { $child = $null }`n"
        . "    }`n"
        . "}`n`n"
        . "$lines -join [Environment]::NewLine`n"
}

UiSelectorPairs(raw) {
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
        pairs.Push({key: key, val: val})
    }
    return pairs
}

UiPowerShellSingleQuoted(text) {
    return "'" StrReplace(text, "'", "''") "'"
}

UiSelectorMatchExpression(raw, curVar := "$cur") {
    props := Map(
        "automationid", "AutomationId",
        "name", "Name",
        "classname", "ClassName",
        "controltype", "ControlType.ProgrammaticName"
    )
    pairs := UiSelectorPairs(raw)
    if !pairs.Length
        return "$true"
    checks := []
    for pair in pairs {
        if !props.Has(pair.key)
            continue
        if (pair.key = "controltype")
            checks.Push("((" curVar ".ControlType) -and (" curVar ".ControlType.ProgrammaticName -eq " UiPowerShellSingleQuoted(pair.val) "))")
        else
            checks.Push(curVar "." props[pair.key] " -eq " UiPowerShellSingleQuoted(pair.val))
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

BuildUiWebClipboardActionPowerShellSource(processName, windowTitle, inputSelector, submitSelector, text) {
    processName := Trim(processName)
    if (processName = "")
        processName := "chrome"
    baseName := RegExReplace(processName, "i)\.exe$", "")
    titleFilter := Trim(windowTitle)
    inputExpr := UiSelectorMatchExpression(inputSelector)
    submitExpr := UiSelectorMatchExpression(submitSelector)

    source := "$ErrorActionPreference = 'Stop'`n"
    source .= "Add-Type -AssemblyName UIAutomationClient`n"
    source .= "Add-Type -AssemblyName UIAutomationTypes`n`n"
    source .= "$hfProcName = " UiPowerShellSingleQuoted(baseName) "`n"
    source .= "$hfTitle = " UiPowerShellSingleQuoted(titleFilter) "`n"
    source .= "$hfText = " UiPowerShellSingleQuoted(text) "`n"
    source .= "$hfInputExpr = { param($cur) " inputExpr " }`n"
    source .= "$hfSubmitExpr = { param($cur) " submitExpr " }`n`n"
    source .= "$procs = Get-Process -Name $hfProcName -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }`n"
    source .= "if ($hfTitle -ne '') { $procs = $procs | Where-Object { $_.MainWindowTitle -like ('*' + $hfTitle + '*') } }`n"
    source .= "$proc = $procs | Select-Object -First 1`n"
    source .= "if (-not $proc) { exit 2 }`n"
    source .= "$root = [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$proc.MainWindowHandle)`n"
    source .= "if (-not $root) { exit 3 }`n"
    source .= "$all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)`n"
    source .= "$input = $null`n"
    source .= "foreach ($el in $all) { $cur = $el.Current; if (& $hfInputExpr $cur) { $input = $el; break } }`n"
    source .= "if (-not $input) { exit 4 }`n"
    source .= "$setOk = $false`n"
    source .= "try { $vp = $input.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); if ($vp) { $vp.SetValue($hfText); $setOk = $true } } catch {}`n"
    source .= "if (-not $setOk) { exit 5 }`n"
    source .= "$clicked = $false`n"
    source .= "if ($hfText -ne '') {`n"
    source .= "    foreach ($el in $all) { $cur = $el.Current; if (& $hfSubmitExpr $cur) {`n"
    source .= "        try { $ip = $el.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern); if ($ip) { $ip.Invoke(); $clicked = $true; break } } catch {}`n"
    source .= "    } }`n"
    source .= "}`n"
    source .= "'OK|set=' + [string]$setOk + '|submit=' + [string]$clicked`n"
    return source
}

RunConfiguredWebClipboardUiAction() {
    inputSelector := HFConfig.Get("apps.hyper_s_input_selector", "")
    if (Trim(inputSelector) = "")
        return false

    query := Trim(A_Clipboard)
    if (query = "") {
        ShowMsg("Clipboard is empty")
        return true
    }

    url := HFConfig.Get("apps.hyper_s_url", "")
    if (url != "")
        ChromeLaunch(url)

    Sleep HFConfig.GetInt("apps.hyper_s_uia_delay_ms", 1200)

    processName := ResolveUiAutomationProcessName(HFConfig.Get("apps.hyper_s_process", ""))
    windowTitle := HFConfig.Get("apps.hyper_s_window", "")
    submitSelector := HFConfig.Get("apps.hyper_s_submit_selector", "")

    ps1 := A_Temp "\\hf-uia-web-action.ps1"
    try FileDelete(ps1)
    source := BuildUiWebClipboardActionPowerShellSource(processName, windowTitle, inputSelector, submitSelector, query)
    try FileAppend(source, ps1, "UTF-8")

    cmd := BuildUiInspectPowerShellCommand(ps1)
    result := RunPowerShellCapture(cmd)
    if (result.code != 0) {
        ForceReleaseHyperModifiers()
        if (result.code = 2)
            ShowMsg("UI web action failed (2): process/window not found for " processName)
        else if (result.code = 3)
            ShowMsg("UI web action failed (3): UIAutomation root unavailable for " processName)
        else
            ShowMsg("UI web action failed (" result.code ")")
        return false
    }
    ShowMsg("UI web action sent")
    return true
}

ResolveUiAutomationProcessName(configuredProcessName := "") {
    candidate := Trim(configuredProcessName)
    if (candidate = "")
        candidate := Trim(AppPath("chrome"))
    if (candidate = "")
        candidate := "chrome.exe"

    if RegExMatch(candidate, 'i)^\s*("[^"]+\.exe"|[^ ]+\.exe)', &m)
        candidate := Trim(m[1], '"')

    SplitPath candidate, &exe
    if (exe != "")
        return exe
    return candidate
}
