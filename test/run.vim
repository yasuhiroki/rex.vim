vim9script

def Log(lines: list<string>)
  var saved = &verbose
  &verbose = 1
  for line in lines
    echomsg line
  endfor
  &verbose = saved
enddef

try
  var root = fnamemodify(expand('<sfile>:p'), ':h:h')
  execute 'set rtp^=' .. fnameescape(root)

  var test_files = sort(globpath(root .. '/test', 'test_*.vim', false, true))
  var total = 0
  var passed = 0
  var failures: list<string> = []

  for file in test_files
    var before_funcs = getcompletion('Test_*', 'function')
    execute 'source ' .. fnameescape(file)
    var after_funcs = getcompletion('Test_*', 'function')
    var new_funcs = filter(after_funcs, (_, fn) => index(before_funcs, fn) < 0)
    var test_names = map(copy(new_funcs), (_, fn) => substitute(fn, '()$', '', ''))

    for fn_name in sort(test_names)
      total += 1
      v:errors = []
      try
        call(fn_name, [])
        if !empty(v:errors)
          add(failures, printf('%s (%s): %s', fn_name, fnamemodify(file, ':t'), join(v:errors, '; ')))
        else
          passed += 1
        endif
      catch
        add(failures, printf('%s (%s): %s @ %s', fn_name, fnamemodify(file, ':t'), v:exception, v:throwpoint))
      endtry
    endfor

    for fn_name in test_names
      execute 'delfunction g:' .. fn_name
    endfor
  endfor

  var lines: list<string> = [
    printf('rex.vim tests: %d/%d passed', passed, total),
  ]
  if !empty(failures)
    lines += ['Failures:'] + map(copy(failures), (_, item) => '  - ' .. item)
    Log(lines)
    cquit 1
  endif

  Log(lines)
  qall!
catch
  Log(['RUNNER ERROR: ' .. v:exception .. ' @ ' .. v:throwpoint])
  cquit 1
endtry
