" Apply reflow operations to Markdown buffers for tests/markdown_reflow.py.
"
" $REFLOW_IN holds a JSON job:
"   {"lines": [...], "filetype": "...", "textwidth": N, "slack": N or null,
"    "ops": [[step, ...], ...]}
" Each op starts from a fresh copy of the lines. A step is "buffer" for
" :MarkdownReflow, or a line number for gqq on that line. $REFLOW_OUT
" receives {"results": [[line, ...], ...]} or {"error": "..."}.

function! s:Run(job) abort
    let results = []
    for op in a:job.ops
        enew!
        execute 'setfiletype ' . a:job.filetype
        let &l:textwidth = a:job.textwidth
        if a:job.slack isnot v:null
            let b:markdown_reflow_slack = a:job.slack
        endif
        call setline(1, a:job.lines)
        for step in op
            if type(step) == v:t_string && step ==# 'buffer'
                silent MarkdownReflow
            elseif type(step) == v:t_number
                call cursor(step, 1)
                silent normal! gqq
            else
                throw 'unknown step: ' . string(step)
            endif
        endfor
        call add(results, getline(1, '$'))
    endfor
    return {'results': results}
endfunction

try
    let s:output = s:Run(json_decode(join(readfile($REFLOW_IN), "\n")))
catch
    let s:output = {'error': v:exception . ' at ' . v:throwpoint}
endtry
call writefile([json_encode(s:output)], $REFLOW_OUT)
qall!
