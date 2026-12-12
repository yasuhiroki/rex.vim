vim9script

import autoload 'rex/cli.vim'

var current_target: string = ''

export def Get(): string
  if !empty(current_target)
    return current_target
  endif
  return get(g:, 'rex_target', '')
enddef

export def Set(block_id: string)
  current_target = trim(block_id)
enddef

export def Clear()
  current_target = ''
enddef

export def SelfBlockId(): string
  return $REX_BLOCK
enddef

export def ShortId(block_id: string): string
  if strlen(block_id) <= 6
    return block_id
  endif
  return strcharpart(block_id, strchars(block_id) - 6)
enddef

def IsTerminalBlock(block: dict<any>): bool
  var creator = get(block, 'creator_name', '')
  return empty(creator) || creator == 'com.superlogical.terminal'
enddef

export def FindSiblingBlock(self_id: string, blocks: list<dict<any>>): string
  if empty(self_id)
    return ''
  endif

  var self_window_id = ''
  for b in blocks
    if get(b, 'block_id', '') == self_id
      self_window_id = get(b, 'window_id', '')
      break
    endif
  endfor
  if empty(self_window_id)
    return ''
  endif

  var siblings: list<string> = []
  for b in blocks
    var bid = get(b, 'block_id', '')
    if bid != self_id && get(b, 'window_id', '') == self_window_id && IsTerminalBlock(b)
      add(siblings, bid)
    endif
  endfor

  return len(siblings) == 1 ? siblings[0] : ''
enddef

export def FormatDir(cwd: string): string
  if empty(cwd)
    return '-'
  endif
  if cwd == '/'
    return '/'
  endif
  var normalized = substitute(cwd, '/\+$', '', '')
  if empty(normalized)
    return '/'
  endif
  var parts = filter(split(normalized, '/', false), (_, p) => !empty(p))
  if len(parts) >= 2
    return parts[-2] .. '/' .. parts[-1]
  endif
  if len(parts) == 1
    return '/' .. parts[0]
  endif
  return normalized
enddef

export def ExtractAgentState(status: dict<any>): string
  var records = get(status, 'records', [])
  if type(records) != v:t_list || empty(records)
    return ''
  endif
  var best: dict<any> = records[-1]
  var best_ts = get(best, 'updated_at', '')
  for rec in records
    if type(rec) != v:t_dict
      continue
    endif
    var ts = get(rec, 'updated_at', '')
    if !empty(ts) && ts >= best_ts
      best_ts = ts
      best = rec
    endif
  endfor
  return get(best, 'state', '')
enddef

def WindowLabels(all_sessions: bool = false): dict<string>
  var labels: dict<string> = {}
  try
    if !all_sessions
      var session = cli.InspectSession()
      for win in get(session, 'windows', [])
        var wid = get(win, 'window_id', '')
        if !empty(wid)
          labels[wid] = get(win, 'label', '')
        endif
      endfor
      return labels
    endif

    for s in cli.ListSessions()
      var sid = get(s, 'session_id', '')
      if empty(sid)
        continue
      endif
      var session = cli.InspectSession(sid)
      for win in get(session, 'windows', [])
        var wid = get(win, 'window_id', '')
        if !empty(wid)
          labels[wid] = get(win, 'label', '')
        endif
      endfor
    endfor
  catch
  endtry
  return labels
enddef

def PadRight(text: string, width: number): string
  var pad = width - strdisplaywidth(text)
  return pad > 0 ? text .. repeat(' ', pad) : text
enddef

export def FormatCandidateDisplays(candidates: list<dict<any>>)
  var win_w = 0
  var id_w = 0
  var dir_w = 0
  for c in candidates
    win_w = max([win_w, strdisplaywidth(c.window_label)])
    id_w = max([id_w, strdisplaywidth(c.short_id)])
    dir_w = max([dir_w, strdisplaywidth(c.dir)])
  endfor

  for c in candidates
    var marker = c.is_self ? '@' : (c.is_current ? '*' : ' ')
    var cmd_label = empty(c.agent_state)
      ? c.process
      : printf('%s (%s)', c.process, c.agent_state)
    var line = printf('%s %s  %s  %s  %s',
      marker,
      PadRight(c.window_label, win_w),
      PadRight(c.short_id, id_w),
      PadRight(c.dir, dir_w),
      cmd_label)
    # Strip trailing spaces only so the leading marker column stays aligned.
    c.display = substitute(line, '\s\+$', '', '')
  endfor
enddef

export def FetchCandidates(all_sessions: bool = false): list<dict<any>>
  var self_id = SelfBlockId()
  var blocks = cli.ListBlocks(all_sessions)
  var effective_target = Get()
  if empty(effective_target) && get(g:, 'rex_auto_select_sibling', true) && !empty(self_id)
    effective_target = FindSiblingBlock(self_id, blocks)
  endif

  var win_labels = WindowLabels(all_sessions)
  var candidates: list<dict<any>> = []

  for b in blocks
    var bid = get(b, 'block_id', '')
    if empty(bid) || !IsTerminalBlock(b)
      continue
    endif

    var wid = get(b, 'window_id', '')
    var win_label = get(win_labels, wid, '')
    if empty(win_label)
      win_label = empty(wid) ? '-' : ShortId(wid)
    endif

    var proc_name = get(b, 'label', 'shell')
    var cwd = ''
    try
      var proc = cli.BlockProcess(bid)
      var fg = get(proc, 'foreground', {})
      if type(fg) == v:t_dict && !empty(get(fg, 'name', ''))
        proc_name = fg.name
        cwd = get(fg, 'cwd', '')
      endif
    catch
    endtry

    var agent_state = ''
    try
      agent_state = ExtractAgentState(cli.BlockProgramStatus(bid))
    catch
    endtry

    var is_self = !empty(self_id) && bid == self_id
    var is_current = !is_self && !empty(effective_target) && bid == effective_target
    add(candidates, {
      block_id: bid,
      short_id: ShortId(bid),
      window_id: wid,
      window_label: win_label,
      process: proc_name,
      agent_state: agent_state,
      cwd: cwd,
      dir: FormatDir(cwd),
      is_self: is_self,
      is_current: is_current,
      display: '',
    })
  endfor

  FormatCandidateDisplays(candidates)
  return candidates
enddef

def ApplySelection(chosen: dict<any>, OnSelected: func(string))
  if get(chosen, 'is_self', false)
    echom 'rex.vim: cannot target current Vim pane'
    return
  endif
  Set(chosen.block_id)
  echom 'rex.vim: target set to ' .. chosen.short_id .. ' (' .. chosen.process .. ')'
  if OnSelected != null_function
    OnSelected(chosen.block_id)
  endif
enddef

export def Select(all_sessions: bool = false, OnSelected: func(string) = null_function)
  var candidates = FetchCandidates(all_sessions)
  if empty(filter(copy(candidates), (_, c) => !c.is_self))
    echom 'rex.vim: no target Rex blocks found'
    return
  endif

  if has('popupwin') && get(g:, 'rex_use_popup', true)
    var lines = map(copy(candidates), (_, c) => c.display)
    popup_menu(lines, {
      title: ' Select Rex Target ',
      padding: [0, 1, 0, 1],
      callback: (_id: number, idx: number) => {
        if idx <= 0
          return
        endif
        ApplySelection(candidates[idx - 1], OnSelected)
      },
    })
    return
  endif

  var prompt_lines = ['Select Rex target block:']
  for i in range(len(candidates))
    add(prompt_lines, printf('%d. %s', i + 1, candidates[i].display))
  endfor
  var choice = inputlist(prompt_lines)
  if choice <= 0 || choice > len(candidates)
    return
  endif
  ApplySelection(candidates[choice - 1], OnSelected)
enddef

export def Resolve(OnReady: func(string), all_sessions: bool = false)
  var pinned = Get()
  if !empty(pinned)
    OnReady(pinned)
    return
  endif

  var self_id = SelfBlockId()
  if get(g:, 'rex_auto_select_sibling', true) && !empty(self_id)
    var blocks = cli.ListBlocks(false)
    var sibling = FindSiblingBlock(self_id, blocks)
    if !empty(sibling)
      OnReady(sibling)
      return
    endif
  endif

  Select(all_sessions, OnReady)
enddef

export def Complete(arglead: string, _cmdline: string, _cursorpos: number): list<string>
  var ids = ['-']
  try
    var candidates = FetchCandidates(false)
    for c in candidates
      if !get(c, 'is_self', false)
        add(ids, c.block_id)
      endif
    endfor
  catch
    return []
  endtry
  return filter(ids, (_, id) => stridx(id, arglead) == 0)
enddef
