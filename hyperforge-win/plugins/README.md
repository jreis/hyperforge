# HyperForge Plugins (MVP)

Drop `.ahk` files in this folder to make them show up in **Hyper+J**.

## Metadata header (optional but recommended)

Add top-of-file comment tags:

```ahk
; @name My Plugin
; @id my.plugin
; @version 0.1.0
; @description Short summary
```

- `@name`: display name in the menu
- `@id`: config key segment used for enable/disable (`plugins.<id>.enabled`)
- `@version`: informational
- `@description`: informational

If tags are missing, HyperForge falls back to filename-derived defaults.

## Runtime behavior

- Plugins are discovered from `paths.plugins_dir` (default: `./plugins`).
- Hyper+J menu shows plugin actions and a toggle action per plugin.
- Disabled plugins do not run.
- Plugins run as separate AutoHotkey processes via `A_AhkPath`.

## Example plugin

```ahk
; @name Example plugin
; @id example
; @version 0.1.0
; @description Minimal HyperForge plugin example.

#Include "..\lib\HFBridge.ahk"
HF_Notify("Example plugin executed")
```
