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

def g:Test_target_fetch_candidates_and_complete()
  $REX_BLOCK = 'block:self'
  cli.SetRunner((cmd: list<string>, _opts: dict<any>): dict<any> => {
    if cmd == ['block', 'ls', '--json']
      var blocks = [
        {block_id: 'block:self', window_id: 'win:1', label: 'vim', creator_name: 'com.superlogical.terminal'},
        {block_id: 'block:agent-111111', window_id: 'win:1', label: 'shell', creator_name: 'com.superlogical.terminal'},
        {block_id: 'block:browser', window_id: 'win:1', label: 'web', creator_name: 'com.superlogical.browser'},
      ]
      return {exit_code: 0, stdout: json_encode({blocks: blocks})}
    endif
    if cmd == ['session', 'inspect', '--json']
      var wins = [{window_id: 'win:1', label: 'Workspace'}]
      return {exit_code: 0, stdout: json_encode({windows: wins})}
    endif
    if cmd == ['block', 'call', '-b', 'block:agent-111111', 'process']
      var proc = {foreground: {name: 'claude', cwd: '/tmp/my-app'}}
      return {exit_code: 0, stdout: json_encode(proc)}
    endif
    return {exit_code: 1, stdout: 'unexpected'}
  })

  try
    var candidates = target.FetchCandidates()
    assert_equal(1, len(candidates))
    assert_equal('block:agent-111111', candidates[0].block_id)
    assert_equal('111111', candidates[0].short_id)
    assert_equal('Workspace', candidates[0].window_label)
    assert_equal('claude', candidates[0].process)
    assert_equal('/tmp/my-app', candidates[0].cwd)
    assert_match('111111\s\+Workspace\s\+claude\s\+my-app', candidates[0].display)

    assert_equal(['block:agent-111111'], target.Complete('block:', '', 0))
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
