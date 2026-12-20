vim9script
# Minimal test runner: sources test/test_*.vim and calls every Test_* function.

&runtimepath = getcwd() .. ',' .. &runtimepath
filetype plugin on
syntax on
set encoding=utf-8 nomore
runtime plugin/planit.vim

var failed = 0
var total = 0
var out: list<string> = []

for file in glob('test/test_*.vim', true, true)
  var before = split(execute('function /^Test_'), "\n")
  execute 'source ' .. file
  for fl in split(execute('function /^Test_'), "\n")
    var fname = matchstr(fl, 'Test_\w\+')
    if fname == '' || index(before, fl) >= 0
      continue
    endif
    total += 1
    v:errors = []
    g:planit_today = '2026-12-08'
    try
      call(fname, [])
    catch
      add(v:errors, v:throwpoint .. ': ' .. v:exception)
    endtry
    silent! %bwipeout!
    var label = fnamemodify(file, ':t:r') .. ' ' .. matchstr(fname, 'Test_\zs.*')
    if empty(v:errors)
      add(out, 'ok   ' .. label)
    else
      failed += 1
      add(out, 'FAIL ' .. label)
      for e in v:errors
        add(out, '       ' .. e)
      endfor
    endif
  endfor
endfor

add(out, printf('%d tests, %d failed', total, failed))
writefile(out, '/dev/stdout')
if failed > 0 || total == 0
  cquit!
endif
qa!
