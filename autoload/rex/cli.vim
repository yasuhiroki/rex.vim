vim9script

var Runner: func(list<string>, dict<any>): dict<any> = null_function

export def RexBin(): string
  return get(g:, 'rex_bin', 'rex')
enddef

export def SetRunner(Fn: func(list<string>, dict<any>): dict<any>)
  Runner = Fn
enddef

export def ResetRunner()
  Runner = null_function
enddef

export def GlobalArgs(): list<string>
  var args: list<string> = []
  var server = get(g:, 'rex_server', '')
  if !empty(server)
    args += ['-S', server]
  endif
  var client = get(g:, 'rex_client', '')
  if !empty(client)
    args += ['-C', client]
  endif
  var timeout = get(g:, 'rex_timeout', '')
  if !empty(timeout)
    args += ['--timeout', timeout]
  endif
  return args
enddef

def DefaultRunner(cmd: list<string>, opts: dict<any>): dict<any>
  var bin = RexBin()
  if !executable(bin)
    throw 'rex.vim: executable not found: ' .. bin
  endif
  var full_cmd = [bin] + cmd
  var out = has_key(opts, 'stdin')
    ? system(full_cmd, opts.stdin)
    : system(full_cmd)
  return {stdout: out, exit_code: v:shell_error}
enddef

export def Run(args: list<string>, opts: dict<any> = {}): dict<any>
  var full_args = GlobalArgs() + args
  var Fn = Runner != null_function ? Runner : DefaultRunner
  return Fn(full_args, opts)
enddef

export def RunChecked(args: list<string>, opts: dict<any> = {}): string
  var res = Run(args, opts)
  if res.exit_code != 0
    var detail = trim(get(res, 'stdout', ''))
    if empty(detail)
      throw printf('rex.vim: command failed with exit code %d', res.exit_code)
    endif
    throw 'rex.vim: ' .. detail
  endif
  return get(res, 'stdout', '')
enddef

export def RunJson(args: list<string>): any
  var out = RunChecked(args)
  var decoded: any
  try
    decoded = json_decode(out)
  catch
    throw 'rex.vim: invalid JSON from rex: ' .. v:exception
  endtry
  return decoded
enddef

export def Send(block_id: string, text: string)
  if empty(text)
    return
  endif
  var args = ['send']
  if !empty(block_id)
    args += ['-b', block_id]
  endif
  # Pass payload via stdin so leading '-' or ARG_MAX limits never break send.
  RunChecked(args, {stdin: text})
enddef

export def SendKey(block_id: string, keys: list<string>)
  if empty(keys)
    throw 'rex.vim: send-key requires at least one key'
  endif
  var args = ['send-key']
  if !empty(block_id)
    args += ['-b', block_id]
  endif
  args += keys
  RunChecked(args)
enddef

export def ListSessions(): list<dict<any>>
  var res = RunJson(['ls', '--json'])
  return get(res, 'sessions', [])
enddef

export def ListBlocks(all_sessions: bool = false): list<dict<any>>
  if !all_sessions
    var res = RunJson(['block', 'ls', '--json'])
    return get(res, 'blocks', [])
  endif

  # rex block ls -A --json requires -s SESSION in Rex 1.0.1, so iterate sessions explicitly.
  var all_blocks: list<dict<any>> = []
  for session in ListSessions()
    var sid = get(session, 'session_id', '')
    if empty(sid)
      continue
    endif
    var res = RunJson(['block', 'ls', '-s', sid, '--json'])
    all_blocks += get(res, 'blocks', [])
  endfor
  return all_blocks
enddef

export def InspectSession(session_id: string = ''): dict<any>
  var args = ['session', 'inspect']
  if !empty(session_id)
    add(args, session_id)
  endif
  add(args, '--json')
  return RunJson(args)
enddef

export def BlockProcess(block_id: string): dict<any>
  return RunJson(['block', 'call', '-b', block_id, 'process'])
enddef

export def BlockProgramStatus(block_id: string): dict<any>
  return RunJson(['block', 'call', '-b', block_id, 'program_status'])
enddef

const INSPECT_BLOCKS_LUA = join([
  'local all = rex.args.all == "1"',
  'local sids = {}',
  'if all then',
  '  for _, s in ipairs((rex.call("session.list") or {}).sessions or {}) do',
  '    table.insert(sids, s.session_id)',
  '  end',
  'else',
  '  local sid = rex.session_id',
  '  if not sid or sid == "" then',
  '    local ss = (rex.call("session.list") or {}).sessions or {}',
  '    if #ss > 0 then sid = ss[1].session_id end',
  '  end',
  '  if sid and sid ~= "" then table.insert(sids, sid) end',
  'end',
  'local blocks = {}',
  'for _, sid in ipairs(sids) do',
  '  local view = rex.call("session.view", {session_id = sid}) or {}',
  '  for _, win in ipairs(view.windows or {}) do',
  '    local wid = win.window_id or ""',
  '    local wlabel = win.label or ""',
  '    for _, layer in ipairs(win.layers or {}) do',
  '      for _, b in ipairs(layer.blocks or {}) do',
  '        if not b.creator_name or b.creator_name == "com.superlogical.terminal" then',
  '          local bid = b.block_id',
  '          local ok_p, proc = pcall(rex.call, "block.method", {',
  '            session_id = sid, block_id = bid, method = "process"',
  '          })',
  '          local ok_s, st = pcall(rex.call, "block.method", {',
  '            session_id = sid, block_id = bid, method = "program_status"',
  '          })',
  '          table.insert(blocks, {',
  '            block_id = bid,',
  '            window_id = wid,',
  '            window_label = wlabel,',
  '            label = b.label or "shell",',
  '            creator_name = b.creator_name or "",',
  '            process = ok_p and proc or nil,',
  '            program_status = ok_s and st or nil,',
  '          })',
  '        end',
  '      end',
  '    end',
  '  end',
  'end',
  'return {blocks = blocks}',
], "\n")

export def InspectBlocks(all_sessions: bool = false): list<dict<any>>
  var res = RunJson(['do', '-e', INSPECT_BLOCKS_LUA, 'all=' .. (all_sessions ? '1' : '0'), '--json'])
  var blocks = get(res, 'blocks', [])
  # Lua encodes empty tables as JSON objects ({}) rather than arrays ([]).
  return type(blocks) == v:t_list ? blocks : []
enddef

export def BlockModes(block_id: string): dict<any>
  return RunJson(['block', 'call', '-b', block_id, 'modes'])
enddef

export def HasBracketedPaste(block_id: string): bool
  try
    var res = BlockModes(block_id)
    var modes = get(res, 'modes', [])
    if type(modes) != v:t_list
      return false
    endif
    for m in modes
      if (get(m, 'name', '') == 'bracketed_paste' || get(m, 'number', -1) == 2004)
          && get(m, 'set', false)
        return true
      endif
    endfor
    return false
  catch
    return false
  endtry
enddef

export def Capture(block_id: string): string
  var args = ['capture']
  if !empty(block_id)
    args += ['-b', block_id]
  endif
  args += ['--trim', '--unwrap']
  return RunChecked(args)
enddef

export def Focus(target_id: string)
  if empty(target_id)
    throw 'rex.vim: focus requires a target'
  endif
  RunChecked(['focus', target_id])
enddef

export def Split(cmd: list<string>, opts: dict<any> = {}): dict<any>
  var args = ['split', '--json']
  var direction = get(opts, 'direction', '')
  if !empty(direction)
    args += ['--split=' .. direction]
  endif
  if !get(opts, 'focus', false)
    args += ['--focus=false']
  endif
  var anchor = get(opts, 'anchor', '')
  if !empty(anchor)
    args += ['-b', anchor]
  endif
  var cwd = get(opts, 'cwd', '')
  if !empty(cwd)
    args += ['-c', cwd]
  endif
  if !empty(cmd)
    args += ['--'] + cmd
  endif
  return RunJson(args)
enddef
