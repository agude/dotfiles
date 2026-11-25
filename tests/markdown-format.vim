set nomodeline

" Without the vimrc, normal-mode Q enters Ex mode and the script never ends.
if maparg('Q', 'n') !=# 'gq'
    call writefile(['Q is not mapped to gq; load the vimrc'], '/dev/stderr', 'a')
    cquit
endif

" A block selection can include both prose and its reference definitions.
setfiletype liquid.markdown
setlocal textwidth=36
let front_matter = ['---', 'description: >', '  Leave this long YAML field unchanged.', '---']
let references = ['[ref]: {% post_url 2020-01-01-post %}', '[two]: https://example.com/another', '  "Optional title"']
let liquid = ['{%- capture card -%}', 'Template text can span multiple lines.',
    \ '', '{% capture nested %}', 'Nested content stays verbatim.', '{% endcapture %}',
    \ '', 'Preserve the rest of the outer capture verbatim.', '{%- endcapture -%}']
let fence = ['~~~~text', 'This line belongs to the fenced code block.', '~~~',
    \ '', 'The shorter fence cannot close the code block.', '~~~~']
let html = ['<details markdown="1">', '<details>Inner block</details>', '',
    \ 'Leave this prose within the outer HTML block alone.', '</details>']
let other_blocks = ['Table | header', '----- | ------', 'cell  | content', '',
    \ 'A long line ending in a hard break using spaces.  ', 'Keep that hard break.', '',
    \ 'A long title in setext form that should stay on one line', '-----']
let containers = ['> A long blockquote that wraps onto a lazy continuation.',
    \ 'This line continues the blockquote.', '',
    \ '- A long list item that wraps onto a lazy continuation.',
    \ 'This line continues the list item.', '',
    \ '  ```text', '  This long code line should stay verbatim, even inside a list item.', '  ```', '',
    \ '  - A nested item with enough text that it will need to wrap under its own marker.', '',
    \ '[^note]:', '    This footnote has enough text to wrap onto more than one line.', '',
    \ '    A second paragraph indented under the same footnote marker should also wrap.', '',
    \ '[^inline]: This inline footnote should keep its marker and indent the later lines.']
let wrapped_containers = ['> A long blockquote that wraps onto',
    \ '> a lazy continuation. This line', '> continues the blockquote.', '',
    \ '- A long list item that wraps onto a', '  lazy continuation. This line',
    \ '  continues the list item.', '',
    \ '  ```text', '  This long code line should stay verbatim, even inside a list item.', '  ```', '',
    \ '  - A nested item with enough text', '    that it will need to wrap under',
    \ '    its own marker.', '',
    \ '[^note]:', '    This footnote has enough text to', '    wrap onto more than one line.', '',
    \ '    A second paragraph indented', '    under the same footnote marker',
    \ '    should also wrap.', '',
    \ '[^inline]: This inline footnote', '    should keep its marker and', '    indent the later lines.']
let original = front_matter
    \ + ['This is the first long paragraph with [several linked',
    \    'words][ref] and `echo  hello world` and {% book_link "A  Title" %} in it.']
    \ + references + [''] + liquid + ['']
    \ + ['Another long paragraph with [an inline link]({% link path.md %}) that wraps nicely.', '']
    \ + fence + [''] + html + [''] + other_blocks + [''] + containers + ['']
    \ + ['The final long paragraph is also wrapped to the selected line width.']
let expected = front_matter
    \ + ['This is the first long paragraph', 'with [several linked words][ref] and',
    \    '`echo  hello world` and', '{% book_link "A  Title" %} in it.']
    \ + references + [''] + liquid + ['']
    \ + ['Another long paragraph with [an', 'inline link]({% link path.md %})', 'that wraps nicely.', '']
    \ + fence + [''] + html + [''] + other_blocks + [''] + wrapped_containers + ['']
    \ + ['The final long paragraph is also', 'wrapped to the selected line width.']

call setline(1, original)
let &l:undolevels = &l:undolevels
execute "normal gg\<C-V>GQ"
call assert_equal(expected, getline(1, '$'), 'Markdown visual Q')
normal ggVGQ
call assert_equal(expected, getline(1, '$'), 'Reflow is idempotent')
silent undo
call assert_equal(original, getline(1, '$'), 'Reflow is a single undo')

" Use normal-mode motions in ordinary Markdown too.
enew!
setfiletype markdown
call assert_equal(78, &l:textwidth, 'Markdown defaults to 78 columns')
setlocal textwidth=24
call setline(1, ['Here is a long paragraph with [a titled link](https://example.com/a_(b) "A title").', '',
    \ 'A second paragraph starts on this line', 'and continues on this line.'])
normal ggQap
call assert_equal(['Here is a long paragraph', 'with [a titled',
    \ 'link](https://example.com/a_(b) "A title").', '',
    \ 'A second paragraph starts on this line', 'and continues on this line.'], getline(1, '$'), 'Qap')
normal GQQ
call assert_equal(['A second paragraph', 'starts on this line and', 'continues on this line.'],
    \ getline(5, '$'), 'QQ expands a partial range to the enclosing paragraph')

enew!
setfiletype liquid.markdown
setlocal textwidth=38
call setline(1, ['{% book_link "Dune" %} is a novel by {% author_link "Frank Herbert" %}',
    \ 'that I read a long time ago and still remember.', '',
    \ '[![Nested image alt text can wrap without splitting either reference][image]][image]', '',
    \ 'The cursor is on this line.'])
call cursor(6, 15)
MarkdownReflow
call assert_equal(['{% book_link "Dune" %} is a novel by', '{% author_link "Frank Herbert" %} that',
    \ 'I read a long time ago and still', 'remember.', '',
    \ '[![Nested image alt text can wrap', 'without splitting either', 'reference][image]][image]', '',
    \ 'The cursor is on this line.'], getline(1, '$'), 'Whole buffer command wraps Liquid and nested images')
call assert_equal([10, 15], [line('.'), col('.')], 'Whole buffer command retains the cursor below edits')

enew!
setfiletype markdown
setlocal textwidth=24
let cursor_paragraph = 'These words will wrap, but the cursor should still point at this word.'
call setline(1, cursor_paragraph)
call cursor(1, match(cursor_paragraph, 'point') + 1)
MarkdownReflow
call assert_equal('point', strpart(getline('.'), col('.') - 1, 5), 'Cursor follows text within reflowed lines')

enew!
setfiletype markdown
let authored = [repeat('word ', 15) . 'abcde', 'Final sentence.', '', 'Other content.']
call setline(1, authored)
normal ggVGQ
call assert_equal(authored, getline(1, '$'), 'Full reflow keeps established 80-column breaks')
normal ggQQ
call assert_equal([trim(repeat('word ', 15)), 'abcde Final sentence.', '', 'Other content.'],
    \ getline(1, '$'), 'Targeted reflow uses the 78-column margin')

enew!
setfiletype markdown
let ragged = ['In 2017, I created some schedules, just to',
    \ 'have some fun tweaking plots. A few months later, I updated them when Caltrain',
    \ 'changed its schedule to accommodate the upcoming program.']
call setline(1, ragged)
MarkdownReflow
call assert_equal(['In 2017, I created some schedules, just to have some fun tweaking plots. A few',
    \ 'months later, I updated them when Caltrain changed its schedule to accommodate',
    \ 'the upcoming program.'], getline(1, '$'), 'Whole buffer reflows a line shortened by an edit')

enew!
setfiletype markdown
setlocal textwidth=40
let b:markdown_reflow_slack = 0
let slack = ['A paragraph wrapped one column past the', 'forty column margin.']
call setline(1, ['A paragraph wrapped one column past the forty', 'column margin.'])
MarkdownReflow
call assert_equal(slack, getline(1, '$'), 'Slack follows the buffer setting at any width')
let b:markdown_reflow_slack = 5
call setline(1, ['A paragraph wrapped one column past the forty', 'column margin.'])
MarkdownReflow
call assert_equal(['A paragraph wrapped one column past the forty', 'column margin.'],
    \ getline(1, '$'), 'Slack keeps wraps within the tolerance')

enew!
setfiletype markdown
setlocal textwidth=40
call setline(1, 'The network maximizes the function $$\log(D(x))$$ in training.')
normal ggQQ
call assert_equal(['The network maximizes the', 'function $$\log(D(x))$$ in training.'],
    \ getline(1, '$'), 'Inline math carries the previous word instead of overflowing')

enew!
setfiletype markdown
setlocal textwidth=18
execute "normal! iTyping past the margin should wrap.\<Esc>"
call assert_equal(['Typing past the', 'margin should', 'wrap.'], getline(1, '$'), 'Insert-mode auto-wrap')

silent %delete _
let multiline = ['This paragraph has `multiline', 'code` that should stay verbatim.']
let multiline += ['', '{% book_link "A title', 'continued on another line" %} is also left verbatim.']
call setline(1, multiline)
call assert_match('skipped 2 paragraph', execute('MarkdownReflow'), 'Report skipped inline markup')
call assert_equal(multiline, getline(1, '$'), 'Preserve multiline code and Liquid')

setlocal filetype=text
call assert_equal('', &l:formatexpr, 'Formatter clears when leaving Markdown')
call assert_equal(0, exists(':MarkdownReflow'), 'Command clears when leaving Markdown')
execute 'edit! ' . fnameescape(tempname() . '/MiniFate/notes.md')
call assert_match('^MyFormatExpr(', &l:formatexpr, 'MiniFate override')
enew!
setfiletype markdown
call assert_equal('markdown_format#Format()', &l:formatexpr, 'MiniFate override stays local')

" Unedited copies of real blog files. The ranges identify their prose paragraphs
" independently of the formatter, leaving front matter, tags, and definitions in place.
let s:fixture_dir = expand('<sfile>:p:h') . '/fixtures/markdown-reflow/'
function! s:CheckFixture(filename, ranges) abort
    enew!
    setfiletype liquid.markdown
    let original = readfile(s:fixture_dir . a:filename)
    call setline(1, original)
    normal ggVGQ
    call assert_equal(original, getline(1, '$'), a:filename . ' keeps the original line breaks')

    let joined = copy(original)
    for [first, last, prefix] in reverse(copy(a:ranges))
        let paragraph = remove(joined, first - 1, last - 1)
        let continuation = map(paragraph[1:], {_, line -> strpart(line, prefix)})
        call insert(joined, join([paragraph[0]] + continuation, ' '), first - 1)
    endfor
    call assert_notequal(original, joined, a:filename . ' fixture actually joins paragraphs')
    silent %delete _
    call setline(1, joined)
    MarkdownReflow
    call assert_equal(original, getline(1, '$'), a:filename . ' restores the original line breaks')
endfunction

call s:CheckFixture('2018-03-14-a_career_starts_with_rejection.md',
    \ [[19, 23, 0], [28, 30, 0], [32, 34, 0], [40, 44, 0], [48, 53, 0], [60, 66, 0]])
call s:CheckFixture('2025-02-02-how_i_write_with_llms_revised.md',
    \ [[21, 23, 0], [28, 30, 0], [32, 34, 0], [40, 42, 0], [44, 48, 0],
    \ [52, 55, 0], [57, 60, 2], [66, 70, 0], [72, 75, 0]])
call s:CheckFixture('fugitive_telemetry.md',
    \ [[22, 25, 0], [36, 39, 0], [41, 45, 0], [47, 54, 0], [56, 62, 0]])

if !empty(v:errors)
    call writefile(v:errors, '/dev/stderr', 'a')
    cquit
endif
qall!
