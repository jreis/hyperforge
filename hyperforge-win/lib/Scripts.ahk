; Scripts.ahk — Hyper + J → run user-authored .ahk automations from scripts\
; Windows parity for macOS HyperForge's JavaScript Scripts (Hyper+⇧Y): AHK already
; *is* a full scripting language, so instead of embedding a second interpreter, each
; script is a standalone .ahk file spawned as its own AutoHotkey process (edits take
; effect on the next run — no reload of HyperForge.ahk needed). HFBridge.ahk gives
; scripts the same `HF.*`-shaped verbs as the macOS bridge (snap/notify/clipboard/
; pasteText/pressKey/launchApp/runShortcut/sleep/log).

global HF_ScriptsGui := 0

RegisterScriptsHotkeys() {
    SeedBuiltInScripts()
    SeedBuiltInPlugins()
    HotIf HyperAllowed
    ; J — Y is region pin. Linux Scripts picker is Hyper+J.
    Hotkey "#^!+j", (*) => ShowScriptsMenu()
    HotIf
}

ScriptsDir() {
    dir := HFConfig.Path("scripts_dir", A_ScriptDir "\scripts")
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

BridgeIncludeLine() {
    return '#Include "' A_ScriptDir '\lib\HFBridge.ahk"`n`n'
}

PluginsDir() {
    dir := HFConfig.Path("plugins_dir", A_ScriptDir "\plugins")
    if !DirExist(dir)
        DirCreate(dir)
    return dir
}

SeedBuiltInScripts() {
    dir := ScriptsDir()
    count := 0
    Loop Files dir "\*.ahk"
        count++
    if (count > 0)
        return

    inc := BridgeIncludeLine()

    _writeScript(dir "\Say hello.ahk"
        , inc
        . '; Say hello — minimal example: one HF call.`n'
        . 'HF_Notify("Hello from HyperForge")`n')

    _writeScript(dir "\Snap left and notify.ahk"
        , inc
        . '; Snap left and notify — HF_Snap + HF_Notify together.`n'
        . 'HF_Snap("left")`n'
        . 'HF_Notify("Snapped left")`n')

    _writeScript(dir "\Uppercase clipboard.ahk"
        , inc
        . '; Uppercase clipboard — HF_ClipboardGet / HF_ClipboardSet round-trip.`n'
        . 'text := HF_ClipboardGet()`n'
        . 'if (text != "") {`n'
        . '    HF_ClipboardSet(StrUpper(text))`n'
        . '    HF_Notify("Clipboard uppercased")`n'
        . '} else {`n'
        . '    HF_Notify("Clipboard is empty")`n'
        . '}`n')

    _writeScript(dir "\New timestamped note.ahk"
        , inc
        . '; New timestamped note — HF_LaunchApp + HF_Sleep + HF_PasteText.`n'
        . 'stamp := FormatTime(, "yyyy-MM-dd HH:mm:ss")`n'
        . 'HF_LaunchApp("notepad.exe")`n'
        . 'HF_Sleep(400)`n'
        . 'HF_PasteText("Note — " stamp "``n")`n')

    _writeScript(dir "\Toggle Focus (Shortcut).ahk"
        , inc
        . '; Toggle Focus — HF_RunShortcut runs a named .ps1 from the shortcuts\ folder.`n'
        . 'HF_RunShortcut("Toggle Focus")`n'
        . 'HF_Sleep(200)`n'
        . 'HF_Notify("Focus toggled")`n')
}

_writeScript(path, source) {
    try FileAppend(source, path, "UTF-8")
}

SeedBuiltInPlugins() {
    dir := PluginsDir()
    count := 0
    Loop Files dir "\*.ahk"
        count++
    if (count > 0)
        return

    inc := BridgeIncludeLine()
    _writeScript(dir "\Example plugin.ahk"
        , '; @name Example plugin`n'
        . '; @id example`n'
        . '; @version 0.1.0`n'
        . '; @description Minimal HyperForge plugin example.`n`n'
        . inc
        . 'HF_Notify("Example plugin executed")`n')
}

PluginSlug(text) {
    slug := RegExReplace(StrLower(text), "[^a-z0-9._-]+", "-")
    slug := RegExReplace(slug, "(^-+)|(-+$)")
    return (slug = "") ? "plugin" : slug
}

PluginFileName(text) {
    name := Trim(RegExReplace(text, '[\\/:*?"<>|]+', " "))
    name := RegExReplace(name, "\s+", " ")
    return (name = "") ? "New plugin" : name
}

ParsePluginMetadata(source, path := "") {
    SplitPath path, &nameNoExt, , , &name
    fallback := (nameNoExt != "") ? nameNoExt : name
    if (fallback = "")
        fallback := "Plugin"

    meta := Map()
    meta["name"] := fallback
    meta["id"] := PluginSlug(fallback)
    meta["version"] := "0.1.0"
    meta["description"] := ""

    if RegExMatch(source, "im)^\s*;\s*@name\s+(.+)$", &m)
        meta["name"] := Trim(m[1])
    if RegExMatch(source, "im)^\s*;\s*@id\s+([A-Za-z0-9._-]+)$", &m)
        meta["id"] := StrLower(Trim(m[1]))
    if RegExMatch(source, "im)^\s*;\s*@version\s+(.+)$", &m)
        meta["version"] := Trim(m[1])
    if RegExMatch(source, "im)^\s*;\s*@description\s+(.+)$", &m)
        meta["description"] := Trim(m[1])

    if (meta["name"] = "")
        meta["name"] := fallback
    if (meta["id"] = "")
        meta["id"] := PluginSlug(meta["name"])
    return meta
}

DiscoverPlugins() {
    dir := PluginsDir()
    plugins := []
    Loop Files dir "\*.ahk" {
        text := ""
        try text := FileRead(A_LoopFileFullPath)
        meta := ParsePluginMetadata(text, A_LoopFileFullPath)
        meta["path"] := A_LoopFileFullPath
        plugins.Push(meta)
    }
    if (plugins.Length > 1) {
        i := 2
        while (i <= plugins.Length) {
            cur := plugins[i]
            j := i - 1
            while (j >= 1 && StrCompare(plugins[j]["name"], cur["name"], true) > 0) {
                plugins[j + 1] := plugins[j]
                j--
            }
            plugins[j + 1] := cur
            i++
        }
    }
    return plugins
}

CreatePluginScaffold(name) {
    name := Trim(name)
    if (name = "")
        return ""
    safeName := PluginFileName(name)
    id := PluginSlug(name)
    path := PluginsDir() "\" safeName ".ahk"
    if FileExist(path)
        return path

    inc := BridgeIncludeLine()
    source := '; @name ' name '`n'
        . '; @id ' id '`n'
        . '; @version 0.1.0`n'
        . '; @description Describe what this plugin does.`n`n'
        . inc
        . 'HF_Notify("Plugin ran")`n'
    try FileAppend(source, path, "UTF-8")
    return path
}

PromptCreatePlugin(*) {
    ib := InputBox("Plugin name", "Create Plugin")
    if ib.Result != "OK"
        return
    name := Trim(ib.Value)
    if (name = "")
        return
    path := CreatePluginScaffold(name)
    if (path = "") {
        ShowMsg("Plugin name required")
        return
    }
    ShowMsg('Plugin ready: "' name '"')
}

PluginEnabled(plugin) {
    return HFConfig.GetBool("plugins." plugin["id"] ".enabled", true)
}

TogglePluginEnabled(plugin, reopenMenu := false, *) {
    key := "plugins." plugin["id"] ".enabled"
    enabled := !PluginEnabled(plugin)
    HFConfig.Set(key, enabled ? "1" : "0", true)
    ShowMsg((enabled ? "Enabled: " : "Disabled: ") plugin["name"])
    if reopenMenu
        SetTimer((*) => ShowScriptsMenu(), -10)
}

RunPlugin(plugin, *) {
    if !PluginEnabled(plugin) {
        ShowMsg("Plugin disabled: " plugin["name"])
        return
    }
    ShowMsg("Running plugin: " plugin["name"])
    try {
        Run '"' A_AhkPath '" /ErrorStdOut "' plugin["path"] '"'
    } catch as e {
        ShowMsg("Plugin error: " e.Message)
    }
}

ShowScriptsMenu(*) {
    dir := ScriptsDir()
    found := false
    uiaScripts := []
    otherScripts := []
    Loop Files dir "\*.ahk" {
        found := true
        label := RegExReplace(A_LoopFileName, "\.ahk$", "")
        row := { label: label, path: A_LoopFileFullPath }
        if RegExMatch(label, "i)^UIA\b")
            uiaScripts.Push(row)
        else
            otherScripts.Push(row)
    }

    rows := []
    for row in uiaScripts
        rows.Push({ label: row.label, fn: RunScript.Bind(row.path) })
    for row in otherScripts
        rows.Push({ label: row.label, fn: RunScript.Bind(row.path) })
    if !found
        rows.Push({ label: "No scripts — open scripts folder", fn: (*) => Run('explorer.exe "' dir '"') })

    plugins := DiscoverPlugins()
    if (plugins.Length > 0) {
        for plugin in plugins {
            state := PluginEnabled(plugin) ? "on" : "off"
            rows.Push({ label: "Plugin: " plugin["name"] " [" state "]", fn: RunPlugin.Bind(plugin) })
            rows.Push({ label: "Toggle plugin: " plugin["name"], fn: TogglePluginEnabled.Bind(plugin, true) })
        }
    }

    rows.Push({ label: "Create new plugin…", fn: (*) => PromptCreatePlugin() })
    rows.Push({ label: "Open scripts folder", fn: (*) => Run('explorer.exe "' dir '"') })
    rows.Push({ label: "Open plugins folder", fn: (*) => Run('explorer.exe "' PluginsDir() '"') })

    global HF_ScriptsGui
    if IsObject(HF_ScriptsGui) {
        try EndHyperUi(HF_ScriptsGui)
        HF_ScriptsGui := 0
    }

    g := Gui("+AlwaysOnTop +ToolWindow", "HyperForge scripts")
    HF_ScriptsGui := g
    BeginHyperUi(g)
    g.SetFont("s10", "Segoe UI")
    g.AddText("w560", "Hyper+J scripts (Up/Down + Enter)")
    list := g.AddListBox("w560 r18")

    labels := []
    for row in rows
        labels.Push(row.label)
    if labels.Length {
        list.Add(labels)
        list.Choose(1)
    }

    runSelected(*) {
        global HF_ScriptsGui
        idx := list.Value
        if (idx < 1 || idx > rows.Length)
            return
        fn := rows[idx].fn
        EndHyperUi(g)
        HF_ScriptsGui := 0
        fn.Call()
    }

    list.OnEvent("DoubleClick", runSelected)
    g.OnEvent("Escape", (*) => EndHyperUi(g))
    g.AddButton("Default w80", "Run").OnEvent("Click", runSelected)
    GuiNavAttach(g, list)
    GuiNavSetCount(rows.Length)
    g.Show()
    list.Focus()
}

RunScript(path, *) {
    SplitPath path, &name
    name := RegExReplace(name, "\.ahk$", "")
    ShowMsg("Running " name)
    try {
        Run '"' A_AhkPath '" /ErrorStdOut "' path '"'
    } catch as e {
        ShowMsg("Script error: " e.Message)
    }
}
