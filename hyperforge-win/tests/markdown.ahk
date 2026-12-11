; Markdown and HTML clipboard checks. Pass --clipboard to exercise the live clipboard.
#Requires AutoHotkey v2.0+
#NoTrayIcon
#SingleInstance Off
#Warn All, Off
#Include "%A_ScriptDir%\..\lib\Utils.ahk"
#Include "%A_ScriptDir%\..\lib\Markdown.ahk"
#Include "%A_ScriptDir%\..\lib\Clipboard.ahk"

OnError((e, mode) => (FileAppend("ERROR " e.Message " line " e.Line "`n" e.Stack "`n", "*"), ExitApp(2)))
fails := 0
checks := 0
Check(got, expected, label) {
    global fails, checks
    checks++
    if (got != expected) {
        fails++
        FileAppend("FAIL " label " got=[" got "] expected=[" expected "]`n", "*")
    }
}

tick := Chr(96)
Check(MarkdownInline('**bold** and *italic* and ~~old~~'), '<strong>bold</strong> and <em>italic</em> and <del>old</del>', 'emphasis')
Check(MarkdownInline(tick '<x>' tick ' & <script>'), '<code>&lt;x&gt;</code> &amp; &lt;script&gt;', 'HTML escaping')
Check(MarkdownInline('[site](https://example.com/?a=1&b=2)'), '<a href="https://example.com/?a=1&amp;b=2">site</a>', 'link')
Check(MarkdownInline('[bad](javascript:alert)'), '[bad](javascript:alert)', 'unsafe link')
Check(MarkdownInline('\*literal\*'), '*literal*', 'escaped markers')
Check(MarkdownToHtml('# Hello`n`nFirst`nsecond'), '<h1>Hello</h1><p>First<br>second</p>', 'paragraphs')
Check(MarkdownToHtml('- one`n  - child`n- two'), '<ul><li>one<ul><li>child</li></ul></li><li>two</li></ul>', 'nested list')
Check(MarkdownToHtml('3. three`n4. four'), '<ol start="3"><li>three</li><li>four</li></ol>', 'ordered list')
Check(MarkdownToHtml('> quoted`n`n---'), '<blockquote><p>quoted</p></blockquote><hr>', 'quote and rule')
Check(MarkdownToHtml(tick tick tick '`n<x>&`n' tick tick tick), '<pre><code>&lt;x&gt;&amp;</code></pre>', 'code fence')
Check(MarkdownToHtml('| Name | Value |`n| --- | --- |`n| A | **B** |'), '<table border="1" cellspacing="0" cellpadding="4"><thead><tr><th>Name</th><th>Value</th></tr></thead><tbody><tr><td>A</td><td><strong>B</strong></td></tr></tbody></table>', 'table')
example := '**Findings from review**`n`n| Question | Answer |`n|---|---|`n| First? | **Yes.** See ' tick 'service-name' tick '. |`n| Second? | **Available.** See ' tick 'web-app' tick '. |`n| Third? | **Not decided.** Review the handoff. |`n| Fourth? | **Not determined.** Review ownership. |'
expected := '<p><strong>Findings from review</strong></p><table border="1" cellspacing="0" cellpadding="4"><thead><tr><th>Question</th><th>Answer</th></tr></thead><tbody><tr><td>First?</td><td><strong>Yes.</strong> See <code>service-name</code>.</td></tr><tr><td>Second?</td><td><strong>Available.</strong> See <code>web-app</code>.</td></tr><tr><td>Third?</td><td><strong>Not decided.</strong> Review the handoff.</td></tr><tr><td>Fourth?</td><td><strong>Not determined.</strong> Review ownership.</td></tr></tbody></table>'
Check(MarkdownToHtml(example), expected, 'four-row email table with bold and inline code')
fragment := '<p>héllo 日本語</p>'
data := HtmlClipboardData(fragment)
RegExMatch(data, 'StartHTML:(\d+)\r\nEndHTML:(\d+)\r\nStartFragment:(\d+)\r\nEndFragment:(\d+)', &offsets)
buf := Buffer(StrPut(data, 'UTF-8'))
StrPut(data, buf, 'UTF-8')
Check(StrGet(buf.Ptr + Integer(offsets[3]), Integer(offsets[4]) - Integer(offsets[3]), 'UTF-8'), fragment, 'UTF-8 fragment offsets')
Check(StrGet(buf.Ptr + Integer(offsets[1]), 6, 'UTF-8'), '<html>', 'HTML start offset')
Check(Integer(offsets[2]), buf.Size - 1, 'HTML end offset')

if (A_Args.Length && A_Args[1] = '--clipboard') {
    original := ClipboardAll()
    try {
        SetHtmlClipboard(fragment, 'héllo 日本語')
        Check(A_Clipboard, 'héllo 日本語', 'clipboard plain text')
        htmlFormat := DllCall('user32\RegisterClipboardFormatW', 'Str', 'HTML Format', 'UInt')
        if !DllCall('user32\OpenClipboard', 'Ptr', A_ScriptHwnd, 'Int')
            throw Error('Could not open clipboard for verification')
        try {
            handle := DllCall('user32\GetClipboardData', 'UInt', htmlFormat, 'Ptr')
            if !handle
                throw Error('HTML clipboard format missing')
            ptr := DllCall('kernel32\GlobalLock', 'Ptr', handle, 'Ptr')
            if !ptr
                throw Error('Could not lock HTML clipboard data')
            try Check(StrGet(ptr, 'UTF-8'), data, 'clipboard HTML data')
            finally DllCall('kernel32\GlobalUnlock', 'Ptr', handle)
        } finally DllCall('user32\CloseClipboard')
    } finally A_Clipboard := original
}
FileAppend((fails ? fails ' failed of ' : 'ok ') checks '`n', '*')
ExitApp(fails ? 1 : 0)
