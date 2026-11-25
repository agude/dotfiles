" Reflow prose without serializing the surrounding Markdown or Liquid.
function! markdown_format#Format() abort
    if mode() =~# '^[iR]'
        return 1
    endif
    call s:Reflow(v:lnum, v:lnum + v:count - 1, {})
    return 0
endfunction

function! markdown_format#Buffer() abort
    let view = winsaveview()
    try
        if &l:formatexpr ==# 'markdown_format#Format()'
            call s:Reflow(1, line('$'), view)
        else
            keepjumps normal! gggqG
        endif
    finally
        call winrestview(view)
    endtry
endfunction

function! s:Reflow(first, last, view) abort
    if !&l:modifiable
        return
    endif

    let width = &l:textwidth > 0 ? &l:textwidth : 78
    let lines = getline(1, '$')
    let whole_buffer = a:first == 1 && a:last >= len(lines)
    let changed = 0
    let skipped = 0
    for paragraph in reverse(s:ProseRanges(lines, a:last - 1, 1))
        if paragraph.end < a:first - 1
            continue
        endif
        let words = s:Words(join(paragraph.lines, "\n"))
        if empty(words)
            let skipped += 1
            continue
        endif
        let wrapped = s:Wrap(words, paragraph.first_prefix, paragraph.next_prefix, width)
        let original = lines[paragraph.start : paragraph.end]
        if wrapped ==# original || (whole_buffer && s:KeepExisting(paragraph, original, width))
            continue
        endif
        if changed
            undojoin
        endif
        let first = paragraph.start + 1
        let last = paragraph.end + 1
        if !empty(a:view)
            call s:AdjustView(a:view, paragraph, original, wrapped)
        endif
        call s:ReplaceLines(first, last, wrapped)
        let changed = 1
    endfor

    if skipped > 0
        echom printf('Markdown reflow skipped %d paragraph(s) with unsupported inline markup.', skipped)
    endif
endfunction

function! s:KeepExisting(paragraph, original, width) abort
    " Whole-buffer reflow keeps established wraps, including older ones made
    " at a narrower width or slightly past the margin, but only when every
    " line is full at the paragraph's own width: the next line's first word
    " would not have fit on it. A line shortened by an edit is reflowed.
    let margin = a:width + get(b:, 'markdown_reflow_slack', 2)
    let widths = map(copy(a:original), {_, line -> strdisplaywidth(line)})
    if max(widths) > margin
        return 0
    endif
    let own_width = min([max(widths), a:width])
    for index in range(len(a:original) - 1)
        let next_word = matchstr(a:paragraph.lines[index + 1], '^\s*\zs\S\+')
        if !s:StartsBlock(next_word)
            \ && strdisplaywidth(a:original[index] . ' ' . next_word) <= own_width
            return 0
        endif
    endfor
    return 1
endfunction

function! s:AdjustView(view, paragraph, original, wrapped) abort
    let offset = len(a:wrapped) - len(a:original)
    if a:view.topline > a:paragraph.end + 1
        let a:view.topline += offset
    endif
    let index = a:view.lnum - a:paragraph.start - 1
    if index >= len(a:original)
        let a:view.lnum += offset
    elseif index >= 0
        let body = a:paragraph.lines[index]
        let prefix_length = strlen(a:original[index]) - strlen(body)
        if a:view.col >= prefix_length
            let before = index > 0 ? join(a:paragraph.lines[: index - 1], '') : ''
            let before .= strpart(body, 0, a:view.col - prefix_length)
            let characters = strchars(substitute(before, '\s', '', 'g'))
            let [line, column] = s:TextPosition(a:wrapped, a:paragraph, characters)
            let a:view.lnum = a:paragraph.start + line + 1
            let a:view.col = column
            let a:view.curswant = strdisplaywidth(strpart(a:wrapped[line], 0, column))
        endif
    endif
endfunction

function! s:TextPosition(lines, paragraph, characters) abort
    let remaining = a:characters
    for index in range(len(a:lines))
        let prefix = index == 0 ? a:paragraph.first_prefix : a:paragraph.next_prefix
        let start = strlen(prefix)
        let length = strchars(substitute(strpart(a:lines[index], start), '\s', '', 'g'))
        if remaining < length
            return [index, match(a:lines[index], '\S', start, remaining + 1)]
        endif
        let remaining -= length
    endfor
    return [len(a:lines) - 1, strlen(a:lines[-1])]
endfunction

function! s:ProseRanges(lines, last, root) abort
    let ranges = []
    let start = 0
    let index = 0
    let structured = 0

    while index < len(a:lines) && start <= a:last
        let line = a:lines[index]
        let verbatim_end = s:VerbatimEnd(a:lines, index, a:root)
        let container = s:Container(line)
        let reference = empty(container) && line =~# '^ \{0,3}\[[^]]\+\]:'
        if verbatim_end >= 0 || reference || !empty(container) || s:ProseBoundary(line)
            if start < index && !structured
                call add(ranges, s:Paragraph(a:lines, start, index - 1))
            endif
            if verbatim_end < 0 && !empty(container)
                let index = s:CollectContainer(a:lines, index, a:last, container, ranges)
            else
                let index = max([index, verbatim_end]) + 1
            endif
            let start = index
            " A reference title or URL can continue on the next line.
            let structured = reference
            continue
        endif
        let structured = structured || s:StructuredLine(line)
        let index += 1
    endwhile

    if start < index && !structured
        call add(ranges, s:Paragraph(a:lines, start, index - 1))
    endif
    return ranges
endfunction

function! s:Paragraph(lines, start, end) abort
    return {'start': a:start, 'end': a:end, 'lines': a:lines[a:start : a:end],
        \ 'first_prefix': '', 'next_prefix': ''}
endfunction

function! s:ProseBoundary(line) abort
    return a:line =~# '^\s*$\|^ \{0,3}#\{1,6}\%(\s\|$\)\|^\s*{:'
endfunction

function! s:StructuredLine(line) abort
    return a:line =~# '^\s\|^[|<]\|^\%([-*=]\s*\)\+$\|^\%(_\s*\)\{3,}$\|^\^\s*$'
        \ || a:line =~# '^:\s\|^:\?-\+:\?\s*|\|  [ \t]*$\|\\$'
endfunction

function! s:Container(line) abort
    let quote = matchstr(a:line, '^ \{0,3}> \?')
    if !empty(quote)
        let continuation = quote =~# ' $' ? quote : quote . ' '
        return {'first': quote, 'next': continuation, 'quote': 1, 'lazy': 1}
    endif

    let note = matchstr(a:line, '^ \{0,3}\[\^[^]]\+\]:\%([ ]\+\|$\)')
    if !empty(note)
        return {'first': note, 'next': '    ', 'quote': 0, 'lazy': 0}
    endif

    if a:line =~# '^\s*\%([-*_]\s*\)\{3,}$'
        return {}
    endif
    let marker = matchstr(a:line, '^ \{0,3}\%([-+*]\|\d\{1,9}[.)]\)\%([ ]\{1,4}\ze\S\|$\)')
    if empty(marker)
        return {}
    endif
    let padding = marker =~# ' $' ? strlen(marker) : strlen(marker) + 1
    return {'first': marker, 'next': repeat(' ', padding), 'quote': 0, 'lazy': 1}
endfunction

function! s:CollectContainer(lines, start, last, container, ranges) abort
    let body = [strpart(a:lines[a:start], strlen(a:container.first))]
    let index = a:start + 1
    let prefix_pattern = a:container.quote ? '^ \{0,3}> \?' : '^ \{' . strlen(a:container.next) . '}'
    while index < len(a:lines)
        let line = a:lines[index]
        let prefix = matchstr(line, prefix_pattern)
        if !empty(prefix)
            call add(body, strpart(line, strlen(prefix)))
        elseif !a:container.quote && line =~# '^\s*$'
            call add(body, '')
        elseif a:container.lazy && s:IsLazyContinuation(body[-1], line)
            call add(body, line)
        else
            break
        endif
        let index += 1
    endwhile

    for paragraph in s:ProseRanges(body, a:last - a:start, 0)
        let outer_prefix = paragraph.start == 0 ? a:container.first : a:container.next
        let paragraph.first_prefix = outer_prefix . paragraph.first_prefix
        let paragraph.next_prefix = a:container.next . paragraph.next_prefix
        let paragraph.start += a:start
        let paragraph.end += a:start
        call add(a:ranges, paragraph)
    endfor
    return index
endfunction

function! s:IsLazyContinuation(previous, line) abort
    " An omitted container prefix is only safe on a prose continuation.
    let block_start = '^\%(\%x60\{3,}\|\~\{3,}\|{[%{]\|\$\$\|\[[^]]\+\]:\)'
    return !s:ProseBoundary(a:previous) && !s:StructuredLine(a:previous) && a:previous !~# block_start
        \ && !s:ProseBoundary(a:line) && !s:StructuredLine(a:line) && a:line !~# block_start
        \ && empty(s:Container(a:line))
endfunction

let s:liquid_tag = '{%-\?\s*'
let s:liquid_blocks = '\%(capture\|case\|citedquote\|comment\|for\|form\|highlight\|if\|paginate\|raw\|tablerow\|unless\)\>'
let s:liquid_directives = '\%(include\|include_relative\|render\|assign\|liquid\|break\|continue\|else\|elsif\|when\|end\w\+\)\>'

function! s:VerbatimEnd(lines, index, root) abort
    let line = a:lines[a:index]
    if a:root && a:index == 0 && line =~# '^---\s*$'
        return s:FindEnd(a:lines, a:index + 1, '^\%(---\|\.\.\.\)\s*$')
    endif

    let fence = matchstr(line, '^ \{0,3}\zs\%(`\{3,}\ze[^`]*$\|\~\{3,}\)')
    if !empty(fence)
        return s:FindEnd(a:lines, a:index + 1, '^ \{0,3}' . escape(fence, '~')
            \ . escape(fence[0], '~') . '*\s*$')
    endif
    if line =~# '^\s*\$\$\s*$'
        return s:FindEnd(a:lines, a:index + 1, '^\s*\$\$\s*$')
    endif

    let liquid_block = matchstr(line, '^\s*' . s:liquid_tag . '\zs' . s:liquid_blocks)
    if !empty(liquid_block)
        let opener = s:liquid_tag . liquid_block . '\>'
        let closer = s:liquid_tag . 'end' . liquid_block . '\>'
        if liquid_block =~# '^\%(comment\|highlight\|raw\)$'
            return s:FindEnd(a:lines, a:index, closer)
        endif
        return s:FindBalancedEnd(a:lines, a:index, opener, closer)
    endif
    if line =~# '^\s*' . s:liquid_tag . s:liquid_directives
        return s:FindEnd(a:lines, a:index, '%}')
    endif

    if line =~# '^\s*<!--'
        return s:FindEnd(a:lines, a:index, '-->')
    endif
    let html_block = matchstr(line,
        \ '\c^\s*<\zs\%(article\|aside\|blockquote\|details\|div\|figure\|footer\|header\|main\|nav\|ol\|pre\|script\|section\|style\|table\|textarea\|ul\)\ze[[:space:]>]')
    if !empty(html_block)
        let closer = '\c</' . html_block . '\s*>'
        if html_block =~? '^\%(pre\|script\|style\|textarea\)$'
            return s:FindEnd(a:lines, a:index, closer)
        endif
        return s:FindBalancedEnd(a:lines, a:index, '\c<' . html_block . '\ze[[:space:]>]', closer)
    endif
    return -1
endfunction

function! s:FindEnd(lines, start, pattern) abort
    for index in range(a:start, len(a:lines) - 1)
        if a:lines[index] =~# a:pattern
            return index
        endif
    endfor
    return len(a:lines) - 1
endfunction

function! s:FindBalancedEnd(lines, start, opener, closer) abort
    let pattern = a:opener . '\|' . a:closer
    let depth = 0
    for index in range(a:start, len(a:lines) - 1)
        let line = a:lines[index]
        let offset = 0
        while 1
            let [tag, start, offset] = matchstrpos(line, pattern, offset)
            if start < 0
                break
            endif
            if tag !~# a:closer
                let depth += 1
            else
                let depth -= 1
                if depth == 0
                    return index
                endif
            endif
        endwhile
    endfor
    return len(a:lines) - 1
endfunction

" Parse the link as a unit so we can wrap its label and keep its target intact.
let s:liquid = '{%[^\r\n]\{-}%}\|{{[^\r\n]\{-}}}'
let s:label = '\[\%([^\[\]\\]\|\\.\|\[[^\[\]]*\]\)*\]'
let s:target_piece = '\%(' . s:liquid . '\|[^()\\\r\n{}]\|\\.\)'
let s:target = '(\%(' . s:target_piece . '\|(' . s:target_piece . ')*\)*)'
let s:link = '^\(' . s:label . '\)\(' . s:target . '\|[ \t\n]*' . s:label . '\)\?\%([[(]\)\@!'

function! s:Words(text) abort
    let remaining = a:text
    let words = []
    let word = ''
    while !empty(remaining)
        let space = matchstr(remaining, '^[ \t\n]\+')
        if !empty(space)
            if !empty(word)
                call add(words, word)
                let word = ''
            endif
            let remaining = strpart(remaining, strlen(space))
            continue
        endif

        if remaining[0] ==# '['
            let link = matchlist(remaining, s:link)
            if empty(link)
                return []
            endif
            let label_words = s:LinkWords(link[1], link[2])
            if empty(label_words)
                return []
            endif
            let label_words[0] = word . label_words[0]
            call extend(words, label_words[:-2])
            let word = label_words[-1]
            let remaining = strpart(remaining, strlen(link[0]))
        else
            let piece = s:InlinePiece(remaining)
            if empty(piece)
                return []
            endif
            let word .= piece
            let remaining = strpart(remaining, strlen(piece))
        endif
    endwhile
    return empty(word) ? words : add(words, word)
endfunction

function! s:LinkWords(label, suffix) abort
    let content = strpart(a:label, 1, strlen(a:label) - 2)
    let words = s:Words(content)
    " Keep the suffix attached even if the source puts it on the next line.
    let suffix = s:JoinSoftBreaks(a:suffix)
    if empty(words)
        return content =~# '\S' ? [] : [s:JoinSoftBreaks(a:label) . suffix]
    endif

    let leading = s:JoinSoftBreaks(matchstr(content, '^[ \t\n]*'))
    let trailing = s:JoinSoftBreaks(matchstr(content, '[ \t\n]*$'))
    let words[0] = '[' . leading . words[0]
    let words[-1] .= trailing . ']' . suffix
    return words
endfunction

function! s:JoinSoftBreaks(text) abort
    return substitute(a:text, '[ \t]*\n[ \t]*', ' ', 'g')
endfunction

function! s:InlinePiece(text) abort
    if a:text[0] ==# '`'
        let opening = matchstr(a:text, '^`\+')
        let end = matchend(a:text, '\%(`\)\@<!' . opening . '\%(`\)\@!', strlen(opening))
        let code = end < 0 ? '' : strpart(a:text, 0, end)
        return code =~# "\n" ? '' : code
    endif
    if a:text =~# '^{[%{]'
        return matchstr(a:text, '^\%(' . s:liquid . '\)')
    endif
    if a:text =~# '^\$\$'
        return matchstr(a:text, '^\$\$[^\r\n]\{-}\$\$')
    endif
    if a:text[0] ==# '<'
        return matchstr(a:text, '^<\%([[:alpha:]][[:alnum:]+.-]*://\|[^ <>@]\+@\)[^ <>\t\r\n]\+>')
    endif
    if a:text[0] ==# "\\"
        return matchstr(a:text, '^\\[^ \t\n]')
    endif
    return matchstr(a:text, '^\%([ \t\n[`<\\]\|{[%{]\|\$\$\)\@!.'
        \ . '\%(\%([ \t\n[`<\\]\|{[%{]\|\$\$\)\@!.\)*')
endfunction

function! s:Wrap(words, first_prefix, next_prefix, width) abort
    let lines = []
    let prefix = a:first_prefix
    let current = [a:words[0]]
    for word in a:words[1:]
        if strdisplaywidth(prefix . join(current + [word])) <= a:width
            call add(current, word)
        elseif !s:StartsBlock(word)
            call add(lines, prefix . join(current))
            let prefix = a:next_prefix
            let current = [word]
        elseif len(current) > 1 && !s:StartsBlock(current[-1])
            " Carry the previous word so the block-like word stays mid-line.
            let carried = remove(current, -1)
            call add(lines, prefix . join(current))
            let prefix = a:next_prefix
            let current = [carried, word]
        else
            call add(current, word)
        endif
    endfor
    return add(lines, prefix . join(current))
endfunction

function! s:StartsBlock(word) abort
    " Breaking before these words can create a new Markdown block.
    return a:word =~# '^[<|>]\|^{:\|^\$\$\|^\[[^]]\+\]:'
        \ || a:word =~# '^\%(\%x60\{3,}\|\~\{3,}\|:[-]\+.*|\)'
        \ || a:word =~# '^\%(#\{1,6}\|[-+*]\|\d\+[.)]\|[-=_*]\{2,}\|\^\|:\)$'
        \ || a:word =~# '^' . s:liquid_tag . '\%(' . s:liquid_blocks . '\|' . s:liquid_directives . '\)'
endfunction

function! s:ReplaceLines(first, last, lines) abort
    let old_count = a:last - a:first + 1
    call setline(a:first, a:lines[: old_count - 1])
    if len(a:lines) > old_count
        undojoin
        call append(a:last, a:lines[old_count :])
    elseif len(a:lines) < old_count
        undojoin
        call deletebufline(bufnr('%'), a:first + len(a:lines), a:last)
    endif
endfunction
