; Markdown-to-HTML conversion and Windows HTML clipboard format for email paste.

MarkdownEscape(text) {
    text := StrReplace(text, "&", "&amp;")
    text := StrReplace(text, "<", "&lt;")
    text := StrReplace(text, ">", "&gt;")
    return StrReplace(text, '"', "&quot;")
}

MarkdownInline(text, depth := 0) {
    if (depth >= 12)
        return MarkdownEscape(text)
    tick := Chr(96)
    patterns := [
        '\\([\\' tick '*_\[\]()~])',
        tick '([^' tick '\n]+)' tick,
        '\[([^\]\n]+)\]\((https?://[^\s)]+|mailto:[^\s)]+)\)',
        '\*\*([^*\n]+)\*\*',
        '__([^_\n]+)__',
        '~~([^~\n]+)~~',
        '(?<!\w)\*([^*\n]+)\*(?!\w)',
        '(?<!\w)_([^_\n]+)_(?!\w)'
    ]
    out := ""
    while (text != "") {
        best := 0, chosen := 0, match := ""
        for i, pattern in patterns {
            pos := RegExMatch(text, pattern, &candidate)
            if (pos && (!best || pos < best))
                best := pos, chosen := i, match := candidate
        }
        if !best
            return out MarkdownEscape(text)
        out .= MarkdownEscape(SubStr(text, 1, best - 1))
        switch chosen {
            case 1: out .= MarkdownEscape(match[1])
            case 2: out .= "<code>" MarkdownEscape(match[1]) "</code>"
            case 3: out .= '<a href="' MarkdownEscape(match[2]) '">' MarkdownInline(match[1], depth + 1) '</a>'
            case 4, 5: out .= "<strong>" MarkdownInline(match[1], depth + 1) "</strong>"
            case 6: out .= "<del>" MarkdownInline(match[1], depth + 1) "</del>"
            case 7, 8: out .= "<em>" MarkdownInline(match[1], depth + 1) "</em>"
        }
        text := SubStr(text, best + match.Len)
    }
    return out
}

MarkdownTableCells(line) {
    line := Trim(line)
    if (SubStr(line, 1, 1) = "|")
        line := SubStr(line, 2)
    if (SubStr(line, -1) = "|")
        line := SubStr(line, 1, -1)
    cells := []
    for cell in StrSplit(line, "|")
        cells.Push(Trim(cell))
    return cells
}

MarkdownIsTableSeparator(line) {
    cells := MarkdownTableCells(line)
    if !InStr(line, "|") || !cells.Length
        return false
    for cell in cells {
        if !RegExMatch(cell, '^:?-{3,}:?$')
            return false
    }
    return true
}

MarkdownToHtml(markdown) {
    lines := StrSplit(NormalizeNewlines(markdown), "`n")
    html := "", paragraph := [], lists := [], code := [], fence := "", quote := false
    i := 1
    while (i <= lines.Length) {
        line := lines[i]
        if (fence != "") {
            if RegExMatch(line, '^\s*' fence '{3,}\s*$') {
                html .= '<pre><code>' MarkdownEscape(Join(code, "`n")) '</code></pre>'
                code := [], fence := ""
            } else
                code.Push(line)
            i++
            continue
        }
        if RegExMatch(line, '^\s*(' Chr(96) '{3,}|~{3,})', &m) {
            MarkdownCloseParagraph(&html, paragraph)
            MarkdownCloseLists(&html, lists)
            if quote
                html .= '</blockquote>', quote := false
            fence := SubStr(m[1], 1, 1)
            i++
            continue
        }
        if (Trim(line) = "") {
            MarkdownCloseParagraph(&html, paragraph)
            MarkdownCloseLists(&html, lists)
            if quote
                html .= '</blockquote>', quote := false
            i++
            continue
        }
        if RegExMatch(line, '^\s{0,3}>\s?(.*)$', &m) {
            MarkdownCloseParagraph(&html, paragraph)
            MarkdownCloseLists(&html, lists)
            if !quote
                html .= '<blockquote>', quote := true
            html .= '<p>' MarkdownInline(m[1]) '</p>'
            i++
            continue
        }
        if quote
            html .= '</blockquote>', quote := false
        if (i < lines.Length && InStr(line, '|') && MarkdownIsTableSeparator(lines[i + 1])) {
            MarkdownCloseParagraph(&html, paragraph)
            MarkdownCloseLists(&html, lists)
            html .= '<table border="1" cellspacing="0" cellpadding="4"><thead><tr>'
            for cell in MarkdownTableCells(line)
                html .= '<th>' MarkdownInline(cell) '</th>'
            html .= '</tr></thead><tbody>'
            i += 2
            while (i <= lines.Length && Trim(lines[i]) != "" && InStr(lines[i], '|')) {
                html .= '<tr>'
                for cell in MarkdownTableCells(lines[i])
                    html .= '<td>' MarkdownInline(cell) '</td>'
                html .= '</tr>'
                i++
            }
            html .= '</tbody></table>'
            continue
        }
        if RegExMatch(line, '^\s{0,3}(#{1,6})\s+(.+?)\s*#*\s*$', &m) {
            MarkdownCloseParagraph(&html, paragraph)
            MarkdownCloseLists(&html, lists)
            level := StrLen(m[1])
            html .= '<h' level '>' MarkdownInline(m[2]) '</h' level '>'
        } else if RegExMatch(line, '^\s{0,3}([-*_])(?:\s*\1){2,}\s*$') {
            MarkdownCloseParagraph(&html, paragraph)
            MarkdownCloseLists(&html, lists)
            html .= '<hr>'
        } else if RegExMatch(line, '^( *)([-+*]|\d+[.)])\s+(.+)$', &m) {
            MarkdownCloseParagraph(&html, paragraph)
            indent := StrLen(m[1]), kind := RegExMatch(m[2], '^\d') ? 'ol' : 'ul'
            while (lists.Length && indent < lists[lists.Length].indent)
                MarkdownCloseList(&html, lists)
            if (lists.Length && indent = lists[lists.Length].indent && kind != lists[lists.Length].kind)
                MarkdownCloseList(&html, lists)
            if (!lists.Length || indent > lists[lists.Length].indent) {
                start := kind = 'ol' ? Integer(RegExReplace(m[2], '[.)]$')) : 1
                html .= '<' kind (start != 1 ? ' start="' start '"' : '') '>'
                lists.Push({indent: indent, kind: kind})
            } else
                html .= '</li>'
            html .= '<li>' MarkdownInline(m[3])
        } else {
            MarkdownCloseLists(&html, lists)
            paragraph.Push(MarkdownInline(line))
        }
        i++
    }
    if (fence != "")
        html .= '<pre><code>' MarkdownEscape(Join(code, "`n")) '</code></pre>'
    MarkdownCloseParagraph(&html, paragraph)
    MarkdownCloseLists(&html, lists)
    if quote
        html .= '</blockquote>'
    return html
}

MarkdownCloseParagraph(&html, paragraph) {
    if paragraph.Length {
        html .= '<p>' Join(paragraph, '<br>') '</p>'
        paragraph.Length := 0
    }
}

MarkdownCloseList(&html, lists) {
    entry := lists.Pop()
    html .= '</li></' entry.kind '>'
}

MarkdownCloseLists(&html, lists) {
    while lists.Length
        MarkdownCloseList(&html, lists)
}

HtmlClipboardData(fragment) {
    prefix := '<html><body><!--StartFragment-->'
    suffix := '<!--EndFragment--></body></html>'
    header := "Version:1.0`r`nStartHTML:0000000000`r`nEndHTML:0000000000`r`nStartFragment:0000000000`r`nEndFragment:0000000000`r`n"
    startHtml := StrPut(header, 'UTF-8') - 1
    startFragment := startHtml + StrPut(prefix, 'UTF-8') - 1
    endFragment := startFragment + StrPut(fragment, 'UTF-8') - 1
    endHtml := endFragment + StrPut(suffix, 'UTF-8') - 1
    return Format("Version:1.0`r`nStartHTML:{:010}`r`nEndHTML:{:010}`r`nStartFragment:{:010}`r`nEndFragment:{:010}`r`n", startHtml, endHtml, startFragment, endFragment) prefix fragment suffix
}

ClipboardGlobalString(text, encoding) {
    units := StrPut(text, encoding)
    size := units * (encoding = 'UTF-16' ? 2 : 1)
    handle := DllCall('kernel32\GlobalAlloc', 'UInt', 0x2, 'UPtr', size, 'Ptr')
    if !handle
        throw Error('Could not allocate clipboard memory')
    ptr := DllCall('kernel32\GlobalLock', 'Ptr', handle, 'Ptr')
    if !ptr {
        DllCall('kernel32\GlobalFree', 'Ptr', handle)
        throw Error('Could not lock clipboard memory')
    }
    StrPut(text, ptr, units, encoding)
    DllCall('kernel32\GlobalUnlock', 'Ptr', handle)
    return handle
}

SetHtmlClipboard(fragment, plainText) {
    htmlHandle := 0, textHandle := 0, opened := false
    try {
        htmlFormat := DllCall('user32\RegisterClipboardFormatW', 'Str', 'HTML Format', 'UInt')
        if !htmlFormat
            throw Error('Could not register HTML clipboard format')
        htmlHandle := ClipboardGlobalString(HtmlClipboardData(fragment), 'UTF-8')
        textHandle := ClipboardGlobalString(plainText, 'UTF-16')
        Loop 10 {
            if DllCall('user32\OpenClipboard', 'Ptr', A_ScriptHwnd, 'Int') {
                opened := true
                break
            }
            Sleep 20
        }
        if !opened
            throw Error('Clipboard is busy')
        if !DllCall('user32\EmptyClipboard', 'Int')
            throw Error('Could not empty clipboard')
        if !DllCall('user32\SetClipboardData', 'UInt', 13, 'Ptr', textHandle, 'Ptr')
            throw Error('Could not set plain text clipboard')
        textHandle := 0
        if !DllCall('user32\SetClipboardData', 'UInt', htmlFormat, 'Ptr', htmlHandle, 'Ptr')
            throw Error('Could not set HTML clipboard')
        htmlHandle := 0
    } finally {
        if opened
            DllCall('user32\CloseClipboard')
        if textHandle
            DllCall('kernel32\GlobalFree', 'Ptr', textHandle)
        if htmlHandle
            DllCall('kernel32\GlobalFree', 'Ptr', htmlHandle)
    }
}
