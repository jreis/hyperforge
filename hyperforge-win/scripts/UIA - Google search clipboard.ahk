#Include "%A_ScriptDir%\..\lib\HFBridge.ahk"

; UIA sample: clipboard -> google.com -> search box -> click Google Search.
; Chrome exposes Google's query box as a ComboBox named "Search" (random AutomationId).
; Edit selectors for your browser/locale if needed.

HF_UIAClipboardToWebAction(
    "https://www.google.com",
    "chrome.exe",
    "",
    "name=Search; controlType=ControlType.ComboBox",
    "name=Google Search; controlType=ControlType.Button",
    1400
)
