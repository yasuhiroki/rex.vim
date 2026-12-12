vim9script

import autoload 'rex/cli.vim'
import autoload 'rex/target.vim'

var root = fnamemodify(expand('<sfile>:p'), ':h:h')
if !exists('g:loaded_rex')
  execute 'source ' .. fnameescape(root .. '/plugin/rex.vim')
endif

var calls: list<dict<any>> = []
var bracketed_paste_enabled = false
var tmp_dir = ''
var saved_rex_block = $REX_BLOCK

def Setup(paste_enabled: bool = false)
  calls = []
  bracketed_paste_enabled = paste_enabled
  $REX_BLOCK = 'block:self'
  target.Set('block:agent-123456')

  cli.SetRunner((cmd: list<string>, opts: dict<any>): dict<any> => {
    add(calls, {cmd: cmd, opts: opts})
    if len(cmd) >= 5 && cmd[0] == 'block' && cmd[1] == 'call' && cmd[4] == 'modes'
      var mode_entry = {name: 'bracketed_paste', number: 2004, set: bracketed_paste_enabled}
      return {exit_code: 0, stdout: json_encode({screen: 'primary', modes: [mode_entry]})}
    endif
    if cmd[0] == 'split'
      return {exit_code: 0, stdout: json_encode({block_ids: ['block:split-999999']})}
    endif
    if cmd[0] == 'capture'
      return {exit_code: 0, stdout: "line one\nline two\n"}
    endif
    if cmd[0] == 'version'
      return {exit_code: 0, stdout: "rex 1.0.1\n"}
    endif
    return {exit_code: 0, stdout: ''}
  })
enddef

def OpenTempFile(name: string, lines: list<string>, ft: string = 'vim')
  tmp_dir = tempname()
  mkdir(tmp_dir, 'p')
  var fpath = tmp_dir .. '/' .. name
  writefile(lines, fpath)
  execute 'edit! ' .. fnameescape(fpath)
  execute 'setlocal filetype=' .. ft
  g:rex_path_mode = 'relative'
enddef

def Teardown()
  cli.ResetRunner()
  target.Clear()
  $REX_BLOCK = saved_rex_block
  unlet! g:rex_path_mode g:rex_bracketed_paste g:rex_split_direction
  if !empty(tmp_dir)
    silent! bwipeout!
    delete(tmp_dir, 'rf')
    tmp_dir = ''
  endif
enddef

def g:Test_rex_send_and_send_key_commands()
  Setup()
  try
    :RexSend hello world
    assert_equal(1, len(calls))
    assert_equal(['send', '-b', 'block:agent-123456'], calls[0].cmd)
    assert_equal('hello world', calls[0].opts.stdin)

    :RexSend! run tests
    assert_equal(3, len(calls))
    assert_equal(['send', '-b', 'block:agent-123456'], calls[1].cmd)
    assert_equal('run tests', calls[1].opts.stdin)
    assert_equal(['send-key', '-b', 'block:agent-123456', 'enter'], calls[2].cmd)

    :RexSendKey ctrl+c enter
    assert_equal(['send-key', '-b', 'block:agent-123456', 'ctrl+c', 'enter'], calls[3].cmd)
  finally
    Teardown()
  endtry
enddef

def g:Test_rex_send_file_and_line()
  Setup()
  try
    OpenTempFile('demo.vim', ['line 1', 'line 2', 'line 3', 'line 4'])
    var rel = fnamemodify(bufname('%'), ':.')
    cursor(2, 1)

    :RexSendFile
    assert_equal('@' .. rel, calls[0].opts.stdin)

    :2,4RexSendFile!
    assert_equal('@' .. rel .. ':2-4', calls[1].opts.stdin)
    assert_equal(['send-key', '-b', 'block:agent-123456', 'enter'], calls[2].cmd)

    :RexSendLine
    assert_equal('@' .. rel .. ':2', calls[3].opts.stdin)

    :2,3RexSendLine
    assert_equal('@' .. rel .. ':2-3', calls[4].opts.stdin)
  finally
    Teardown()
  endtry
enddef

def g:Test_rex_send_text_bracketed_paste_auto_and_off()
  Setup(true)
  try
    OpenTempFile('paste.py', ['def a():', '    return 1', '    # end'])
    cursor(1, 1)

    :RexSendText
    assert_equal(1, len(calls))
    assert_equal('def a():', calls[0].opts.stdin)

    :1,2RexSendText
    assert_equal(3, len(calls))
    assert_equal(['block', 'call', '-b', 'block:agent-123456', 'modes'], calls[1].cmd)
    assert_equal("\x1b[200~def a():\n    return 1\x1b[201~", calls[2].opts.stdin)
  finally
    Teardown()
  endtry

  Setup(false)
  try
    OpenTempFile('paste2.py', ['one', 'two'])
    :1,2RexSendText
    assert_equal("one\ntwo", calls[1].opts.stdin)
  finally
    Teardown()
  endtry
enddef

def g:Test_rex_send_snippet_and_ask()
  Setup(false)
  try
    OpenTempFile('code.ts', ['const a = 1;', 'const b = 2;', 'const c = 3;'], 'typescript')
    var rel = fnamemodify(bufname('%'), ':.')
    cursor(2, 1)

    :1,2RexSendSnippet
    assert_equal('@' .. rel .. ":1-2\n```typescript\nconst a = 1;\nconst b = 2;\n```", calls[1].opts.stdin)

    calls = []
    :RexAsk explain this line
    assert_equal(2, len(calls))
    assert_equal('@' .. rel .. ':2 explain this line', calls[0].opts.stdin)
    assert_equal(['send-key', '-b', 'block:agent-123456', 'enter'], calls[1].cmd)

    calls = []
    :2,3RexAsk! refactor this
    assert_equal(3, len(calls))
    assert_equal('@' .. rel .. ":2-3\n```typescript\nconst b = 2;\nconst c = 3;\n```\n\nrefactor this", calls[1].opts.stdin)
    assert_equal(['send-key', '-b', 'block:agent-123456', 'enter'], calls[2].cmd)
  finally
    Teardown()
  endtry
enddef

def g:Test_rex_split_focus_capture_target_and_raw()
  Setup()
  try
    :RexSplit claude --resume
    assert_equal(['split', '--json', '--split=right', '--focus=false', '-b', 'block:self', '-c', getcwd(), '--', 'claude', '--resume'], calls[0].cmd)
    assert_equal('block:split-999999', target.Get())

    :RexFocus
    assert_equal(['focus', 'block:split-999999'], calls[1].cmd)

    :RexCapture
    assert_equal(['capture', '-b', 'block:split-999999', '--trim', '--unwrap'], calls[2].cmd)
    assert_equal(['line one', 'line two'], getline(1, '$'))
    assert_equal('nofile', &buftype)
    bwipeout!

    :Rex version
    assert_equal(['version'], calls[3].cmd)

    :RexTarget -
    assert_equal('', target.Get())
  finally
    Teardown()
  endtry
enddef

def g:Test_rex_visual_plug_mapping()
  Setup(false)
  try
    OpenTempFile('vis.txt', ['first line', 'second line', 'third line'], 'text')
    var rel = fnamemodify(bufname('%'), ':.')
    xmap <buffer> <F4> <Plug>(rex-send-text)
    feedkeys("ggwve\<F4>", 'xt')
    assert_equal(1, len(calls))
    assert_equal('line', calls[0].opts.stdin)

    calls = []
    xmap <buffer> <F5> <Plug>(rex-send-line)
    feedkeys("2GVj\<F5>", 'xt')
    assert_equal(1, len(calls))
    assert_equal('@' .. rel .. ':2-3', calls[0].opts.stdin)
  finally
    Teardown()
  endtry
enddef
