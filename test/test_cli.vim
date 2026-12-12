vim9script

import autoload 'rex/cli.vim'

var calls: list<dict<any>> = []
var next_responses: list<dict<any>> = []

def MockRunner(cmd: list<string>, opts: dict<any>): dict<any>
  add(calls, {cmd: cmd, opts: opts})
  if !empty(next_responses)
    return remove(next_responses, 0)
  endif
  return {stdout: '{}', exit_code: 0}
enddef

def Setup(responses: list<dict<any>> = [])
  calls = []
  next_responses = copy(responses)
  cli.SetRunner(MockRunner)
enddef

def Teardown()
  cli.ResetRunner()
  unlet! g:rex_server g:rex_client g:rex_timeout
enddef

def g:Test_cli_send_uses_stdin_and_guards_empty()
  Setup([{stdout: '', exit_code: 0}])
  try
    cli.Send('block:123', '')
    assert_equal(0, len(calls))

    cli.Send('block:123', "hello\nworld")
    assert_equal(1, len(calls))
    assert_equal(['send', '-b', 'block:123'], calls[0].cmd)
    assert_equal("hello\nworld", calls[0].opts.stdin)
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_send_key_passes_multiple_keys_and_guards_empty()
  Setup([{stdout: '', exit_code: 0}])
  try
    var threw = false
    try
      cli.SendKey('block:123', [])
    catch /at least one key/
      threw = true
    endtry
    assert_true(threw)

    cli.SendKey('block:123', ['ctrl+c', 'enter'])
    assert_equal(1, len(calls))
    assert_equal(['send-key', '-b', 'block:123', 'ctrl+c', 'enter'], calls[0].cmd)
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_global_args_and_run_checked_error()
  Setup([{stdout: "connection refused\n", exit_code: 1}])
  g:rex_server = 'devbox'
  g:rex_client = 'macbook'
  g:rex_timeout = '5s'
  try
    var threw = false
    try
      cli.RunChecked(['ls'])
    catch /rex\.vim: connection refused/
      threw = true
    endtry
    assert_true(threw)
    assert_equal(['-S', 'devbox', '-C', 'macbook', '--timeout', '5s', 'ls'], calls[0].cmd)
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_run_json_invalid_throws()
  Setup([{stdout: 'not-json', exit_code: 0}])
  try
    var threw = false
    try
      cli.RunJson(['ls', '--json'])
    catch /invalid JSON/
      threw = true
    endtry
    assert_true(threw)
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_has_bracketed_paste_checks_modes_and_falls_back()
  Setup([
    {stdout: json_encode({screen: 'primary', modes: [{name: 'bracketed_paste', number: 2004, set: true}]}), exit_code: 0},
    {stdout: json_encode({screen: 'primary', modes: [{name: 'bracketed_paste', number: 2004, set: false}]}), exit_code: 0},
    {stdout: 'block not found', exit_code: 1},
  ])
  try
    assert_true(cli.HasBracketedPaste('block:1'))
    assert_false(cli.HasBracketedPaste('block:2'))
    assert_false(cli.HasBracketedPaste('block:missing'))
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_split_capture_and_focus()
  Setup([
    {stdout: json_encode({block_ids: ['block:new']}), exit_code: 0},
    {stdout: "captured output\n", exit_code: 0},
    {stdout: '', exit_code: 0},
  ])
  try
    var res = cli.Split(['agy'], {direction: 'right', focus: false, anchor: 'block:self', cwd: '/tmp/proj'})
    assert_equal(['block:new'], res.block_ids)
    assert_equal(['split', '--json', '--split=right', '--focus=false', '-b', 'block:self', '-c', '/tmp/proj', '--', 'agy'], calls[0].cmd)

    var cap = cli.Capture('block:new')
    assert_equal("captured output\n", cap)
    assert_equal(['capture', '-b', 'block:new', '--trim', '--unwrap'], calls[1].cmd)

    cli.Focus('block:new')
    assert_equal(['focus', 'block:new'], calls[2].cmd)
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_list_sessions_all_blocks_and_program_status()
  Setup([
    {stdout: json_encode({sessions: [{session_id: 'session:1'}, {session_id: 'session:2'}]}), exit_code: 0},
    {stdout: json_encode({blocks: [{block_id: 'b1'}]}), exit_code: 0},
    {stdout: json_encode({blocks: [{block_id: 'b2'}]}), exit_code: 0},
    {stdout: json_encode({session_id: 'session:1'}), exit_code: 0},
    {stdout: json_encode({records: [{state: 'working'}]}), exit_code: 0},
  ])
  try
    var blocks = cli.ListBlocks(true)
    assert_equal([{block_id: 'b1'}, {block_id: 'b2'}], blocks)
    assert_equal(['ls', '--json'], calls[0].cmd)
    assert_equal(['block', 'ls', '-s', 'session:1', '--json'], calls[1].cmd)
    assert_equal(['block', 'ls', '-s', 'session:2', '--json'], calls[2].cmd)

    var inspected = cli.InspectSession('session:1')
    assert_equal('session:1', inspected.session_id)
    assert_equal(['session', 'inspect', 'session:1', '--json'], calls[3].cmd)

    var st = cli.BlockProgramStatus('b1')
    assert_equal('working', st.records[0].state)
    assert_equal(['block', 'call', '-b', 'b1', 'program_status'], calls[4].cmd)
  finally
    Teardown()
  endtry
enddef

def g:Test_cli_inspect_blocks_single_call_and_empty_dict_guard()
  Setup([
    {stdout: json_encode({blocks: [{block_id: 'b1', window_label: 'W1'}]}), exit_code: 0},
    {stdout: json_encode({blocks: {}}), exit_code: 0},
  ])
  try
    var b1 = cli.InspectBlocks(false)
    assert_equal([{block_id: 'b1', window_label: 'W1'}], b1)
    assert_equal('do', calls[0].cmd[0])
    assert_equal('-e', calls[0].cmd[1])
    assert_equal('all=0', calls[0].cmd[3])
    assert_equal('--json', calls[0].cmd[4])

    var b2 = cli.InspectBlocks(true)
    assert_equal([], b2)
    assert_equal('all=1', calls[1].cmd[3])
  finally
    Teardown()
  endtry
enddef
