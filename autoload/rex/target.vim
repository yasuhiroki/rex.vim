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

def WindowLabels(): dict<string>
  var labels: dict<string> = {}
  try
    var session = cli.InspectSession()
    for win in get(session, 'windows', [])
      var wid = get(win, 'window_id', '')
      if !empty(wid)
        labels[wid] = get(win, 'label', '')
      endif
    endfor
  catch
  endtry
  return labels
enddef

def CwdTail(cwd: string): string
  if empty(cwd)
    return ''
  endif
  return fnamemodify(cwd, ':t')
enddef

export def FetchCandidates(all_sessions: bool = false): list<dict<any>>
  var self_id = SelfBlockId()
  var blocks = cli.ListBlocks(all_sessions)
  var win_labels = WindowLabels()
  var candidates: list<dict<any>> = []

  for b in blocks
    var bid = get(b, 'block_id', '')
    if empty(bid) || bid == self_id || !IsTerminalBlock(b)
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

    var short_id = ShortId(bid)
    var display = printf('%s  %-16s  %-12s  %s', short_id, win_label, proc_name, CwdTail(cwd))
    add(candidates, {
      block_id: bid,
      short_id: short_id,
      window_id: wid,
      window_label: win_label,
      process: proc_name,
      cwd: cwd,
      display: trim(display),
    })
  endfor

  return candidates
enddef

export def Select(all_sessions: bool = false, OnSelected: func(string) = null_function)
  var candidates = FetchCandidates(all_sessions)
  if empty(candidates)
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
        var chosen = candidates[idx - 1]
        Set(chosen.block_id)
        echom 'rex.vim: target set to ' .. chosen.short_id .. ' (' .. chosen.process .. ')'
        if OnSelected != null_function
          OnSelected(chosen.block_id)
        endif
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
  var chosen = candidates[choice - 1]
  Set(chosen.block_id)
  echom 'rex.vim: target set to ' .. chosen.short_id .. ' (' .. chosen.process .. ')'
  if OnSelected != null_function
    OnSelected(chosen.block_id)
  endif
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
      add(ids, c.block_id)
    endfor
  catch
    return []
  endtry
  return filter(ids, (_, id) => stridx(id, arglead) == 0)
enddef
