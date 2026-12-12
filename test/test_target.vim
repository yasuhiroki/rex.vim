vim9script

import autoload 'rex/cli.vim'
import autoload 'rex/target.vim'

var saved_rex_block = $REX_BLOCK

def Cleanup()
  cli.ResetRunner()
  target.Clear()
  $REX_BLOCK = saved_rex_block
  unlet! g:rex_target g:rex_auto_select_sibling
enddef

def g:Test_target_state_and_short_id()
  try
    target.Clear()
    unlet! g:rex_target
    assert_equal('', target.Get())

    g:rex_target = 'block:global-123456'
    assert_equal('block:global-123456', target.Get())

    target.Set('  block:pinned-abcdef  ')
    assert_equal('block:pinned-abcdef', target.Get())

    target.Clear()
    assert_equal('block:global-123456', target.Get())

    assert_equal('abcdef', target.ShortId('block:pinned-abcdef'))
    assert_equal('abc', target.ShortId('abc'))
  finally
    Cleanup()
  endtry
enddef

def g:Test_target_find_sibling_block()
  var blocks = [
    {block_id: 'block:self', window_id: 'win:1', creator_name: 'com.superlogical.terminal'},
    {block_id: 'block:agent', window_id: 'win:1', creator_name: 'com.superlogical.terminal'},
    {block_id: 'block:other-win', window_id: 'win:2', creator_name: 'com.superlogical.terminal'},
    {block_id: 'block:browser', window_id: 'win:1', creator_name: 'com.superlogical.browser'},
  ]
  assert_equal('block:agent', target.FindSiblingBlock('block:self', blocks))
  assert_equal('', target.FindSiblingBlock('', blocks))
  assert_equal('', target.FindSiblingBlock('block:missing', blocks))
  assert_equal('', target.FindSiblingBlock('block:other-win', blocks))

  var crowded = blocks + [{block_id: 'block:extra', window_id: 'win:1', creator_name: 'com.superlogical.terminal'}]
  assert_equal('', target.FindSiblingBlock('block:self', crowded))
enddef

def g:Test_target_format_dir_and_extract_agent_state()
  assert_equal('-', target.FormatDir(''))
  assert_equal('/', target.FormatDir('/'))
  assert_equal('/tmp', target.FormatDir('/tmp'))
  assert_equal('rex.vim/main', target.FormatDir('/Users/yasuhiroki/src/github.com/yasuhiroki/rex.vim/main'))
  assert_equal('rex.vim/main', target.FormatDir('/Users/yasuhiroki/src/github.com/yasuhiroki/rex.vim/main/'))

  assert_equal('', target.ExtractAgentState({}))
  assert_equal('', target.ExtractAgentState({records: []}))
  assert_equal('idle', target.ExtractAgentState({records: [{state: 'idle', updated_at: '2026-12-12T10:00:00Z'}]}))
  var multi = {records: [
    {state: 'idle', updated_at: '2026-12-12T10:00:00Z'},
    {state: 'working', updated_at: '2026-12-12T12:00:00Z'},
    {state: 'done', updated_at: '2026-12-12T11:00:00Z'},
  ]}
  assert_equal('working', target.ExtractAgentState(multi))
enddef

def g:Test_target_fetch_candidates_and_complete()
  $REX_BLOCK = 'block:self-000000'
  target.Set('block:agent-111111')
  cli.SetRunner((cmd: list<string>, _opts: dict<any>): dict<any> => {
    if cmd == ['block', 'ls', '--json']
      var blocks = [
        {block_id: 'block:self-000000', window_id: 'win:1', label: 'vim', creator_name: 'com.superlogical.terminal'},
        {block_id: 'block:agent-111111', window_id: 'win:1', label: 'shell', creator_name: 'com.superlogical.terminal'},
        {block_id: 'block:other-222222', window_id: 'win:2', label: 'shell', creator_name: 'com.superlogical.terminal'},
        {block_id: 'block:browser', window_id: 'win:1', label: 'web', creator_name: 'com.superlogical.browser'},
      ]
      return {exit_code: 0, stdout: json_encode({blocks: blocks})}
    endif
    if cmd == ['session', 'inspect', '--json']
      var wins = [{window_id: 'win:1', label: 'Workspace'}, {window_id: 'win:2', label: 'Logs'}]
      return {exit_code: 0, stdout: json_encode({windows: wins})}
    endif
    if cmd == ['block', 'call', '-b', 'block:self-000000', 'process']
      return {exit_code: 0, stdout: json_encode({foreground: {name: 'vim', cwd: '/Users/u/rex.vim/main'}})}
    endif
    if cmd == ['block', 'call', '-b', 'block:agent-111111', 'process']
      return {exit_code: 0, stdout: json_encode({foreground: {name: 'agy', cwd: '/Users/u/rex.vim/main'}})}
    endif
    if cmd == ['block', 'call', '-b', 'block:other-222222', 'process']
      return {exit_code: 0, stdout: json_encode({foreground: {name: 'zsh', cwd: '/tmp/my-app'}})}
    endif
    if cmd == ['block', 'call', '-b', 'block:agent-111111', 'program_status']
      return {exit_code: 0, stdout: json_encode({records: [{state: 'working', updated_at: '2026-12-12T10:00:00Z'}]})}
    endif
    if len(cmd) >= 5 && cmd[4] == 'program_status'
      return {exit_code: 0, stdout: json_encode({records: []})}
    endif
    return {exit_code: 1, stdout: 'unexpected'}
  })

  try
    var candidates = target.FetchCandidates()
    assert_equal(3, len(candidates))

    assert_true(candidates[0].is_self)
    assert_false(candidates[0].is_current)
    assert_equal('@ Workspace  000000  rex.vim/main  vim', candidates[0].display)

    assert_false(candidates[1].is_self)
    assert_true(candidates[1].is_current)
    assert_equal('* Workspace  111111  rex.vim/main  agy (working)', candidates[1].display)

    assert_false(candidates[2].is_self)
    assert_false(candidates[2].is_current)
    assert_equal('  Logs       222222  tmp/my-app    zsh', candidates[2].display)

    assert_equal(['block:agent-111111', 'block:other-222222'], target.Complete('block:', '', 0))
    assert_equal(['-'], target.Complete('-', '', 0))
  finally
    Cleanup()
  endtry
enddef

def g:Test_target_resolve_uses_pinned_or_single_sibling()
  var cli_calls = 0
  $REX_BLOCK = 'block:self'
  cli.SetRunner((cmd: list<string>, _opts: dict<any>): dict<any> => {
    cli_calls += 1
    if cmd == ['block', 'ls', '--json']
      var blocks = [
        {block_id: 'block:self', window_id: 'win:1', creator_name: 'com.superlogical.terminal'},
        {block_id: 'block:sibling', window_id: 'win:1', creator_name: 'com.superlogical.terminal'},
      ]
      return {exit_code: 0, stdout: json_encode({blocks: blocks})}
    endif
    return {exit_code: 1, stdout: 'unexpected'}
  })

  try
    target.Set('block:pinned')
    var got = ''
    target.Resolve((id: string) => {
      got = id
    })
    assert_equal('block:pinned', got)
    assert_equal(0, cli_calls)

    target.Clear()
    got = ''
    target.Resolve((id: string) => {
      got = id
    })
    assert_equal('block:sibling', got)
    assert_equal(1, cli_calls)
  finally
    Cleanup()
  endtry
enddef
