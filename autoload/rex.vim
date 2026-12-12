vim9script

import autoload 'rex/cli.vim'
import autoload 'rex/format.vim'
import autoload 'rex/target.vim'

const KNOWN_SUBCOMMANDS = [
  'block', 'capture', 'client', 'config', 'cp', 'do', 'events',
  'focus', 'forward', 'hosts', 'kill', 'list', 'ls', 'move', 'new',
  'open', 'resize', 'run', 'send', 'send-key', 'server', 'session',
  'split', 'swap', 'version', 'wait', 'whoami', 'window', 'zoom',
]

const COMMON_KEYS = [
  'enter', 'tab', 'escape', 'backspace', 'space',
  'up', 'down', 'left', 'right',
  'ctrl+c', 'ctrl+d', 'ctrl+z', 'ctrl+l', 'shift+tab',
]

def Error(msg: string)
  echohl ErrorMsg
  echom msg
  echohl None
enddef

def RunGuarded(Fn: func())
  try
    Fn()
  catch /^rex\.vim:/
    Error(v:exception)
  endtry
enddef

def SendPayload(block_id: string, text: string, submit: bool)
  if empty(text)
    return
  endif

  var payload = text
  var paste_mode = get(g:, 'rex_bracketed_paste', 'auto')
  if stridx(text, "\n") >= 0
    if paste_mode == 'always' || (paste_mode == 'auto' && cli.HasBracketedPaste(block_id))
      payload = format.WrapBracketedPaste(text)
    endif
  endif

  cli.Send(block_id, payload)
  if submit
    cli.SendKey(block_id, ['enter'])
  endif
enddef

def BufferPath(): string
  var name = bufname('%')
  if empty(name) || !empty(&buftype)
    throw 'rex.vim: current buffer has no file path'
  endif
  return format.ResolvePath(name)
enddef

def BufferLocation(line1: number, line2: number, rng: number): string
  var path = BufferPath()
  if rng == 0
    return format.FormatLocation(path)
  endif
  return format.FormatLocation(path, line1, line2)
enddef

export def Target(all_sessions: bool, arg: string)
  RunGuarded(() => {
    var trimmed = trim(arg)
    if trimmed == '-'
      target.Clear()
      echom 'rex.vim: target cleared'
      return
    endif
    if !empty(trimmed)
      target.Set(trimmed)
      echom 'rex.vim: target set to ' .. target.ShortId(trimmed)
      return
    endif
    target.Select(all_sessions)
  })
enddef

export def Status()
  RunGuarded(() => {
    var self_id = target.SelfBlockId()
    var pinned = target.Get()
    var self_label = empty(self_id) ? 'none' : target.ShortId(self_id)
    var target_label = empty(pinned) ? 'auto' : target.ShortId(pinned)
    echom printf('rex.vim: self=%s target=%s', self_label, target_label)
  })
enddef

export def Send(submit: bool, text: string)
  RunGuarded(() => {
    if empty(text)
      throw 'rex.vim: nothing to send'
    endif
    target.Resolve((block_id: string) => {
      SendPayload(block_id, text, submit)
    })
  })
enddef

export def SendKey(args: string)
  RunGuarded(() => {
    var keys = format.SplitArgs(args)
    if empty(keys)
      throw 'rex.vim: send-key requires at least one key'
    endif
    target.Resolve((block_id: string) => {
      cli.SendKey(block_id, keys)
    })
  })
enddef

export def SendFile(submit: bool, line1: number, line2: number, rng: number)
  RunGuarded(() => {
    var loc = BufferLocation(line1, line2, rng)
    target.Resolve((block_id: string) => {
      SendPayload(block_id, loc, submit)
    })
  })
enddef

export def SendLine(submit: bool, line1: number, line2: number, rng: number)
  RunGuarded(() => {
    var path = BufferPath()
    var s = rng == 0 ? line('.') : line1
    var e = rng == 0 ? line('.') : line2
    var loc = format.FormatLocation(path, s, e)
    target.Resolve((block_id: string) => {
      SendPayload(block_id, loc, submit)
    })
  })
enddef

export def SendText(submit: bool, line1: number, line2: number, rng: number)
  RunGuarded(() => {
    var text = format.ExtractText(line1, line2, rng)
    if empty(text)
      throw 'rex.vim: selected text is empty'
    endif
    target.Resolve((block_id: string) => {
      SendPayload(block_id, text, submit)
    })
  })
enddef

export def SendSnippet(submit: bool, line1: number, line2: number, rng: number)
  RunGuarded(() => {
    var text = format.ExtractText(line1, line2, rng)
    if empty(text)
      throw 'rex.vim: selected text is empty'
    endif
    var path = empty(&buftype) && !empty(bufname('%')) ? format.ResolvePath(bufname('%')) : ''
    var s = rng == 0 ? line('.') : line1
    var e = rng == 0 ? line('.') : line2
    var loc = empty(path) ? '' : format.FormatLocation(path, s, e)
    var snippet = format.FormatSnippet(loc, text, &filetype)
    target.Resolve((block_id: string) => {
      SendPayload(block_id, snippet, submit)
    })
  })
enddef

export def Ask(include_snippet: bool, line1: number, line2: number, rng: number, instruction_arg: string)
  RunGuarded(() => {
    var path = empty(&buftype) && !empty(bufname('%')) ? format.ResolvePath(bufname('%')) : ''
    var loc = ''
    var snippet = ''

    if !empty(path)
      if rng == 0
        loc = format.FormatLocation(path, line('.'))
      else
        loc = format.FormatLocation(path, line1, line2)
      endif
    endif

    if include_snippet
      var text = format.ExtractText(line1, line2, rng)
      if !empty(text)
        snippet = format.FormatSnippet(loc, text, &filetype)
      endif
    endif

    var instruction = trim(instruction_arg)
    if empty(instruction)
      var prompt = empty(loc) ? 'Rex instruction: ' : printf('Rex (%s): ', loc)
      instruction = trim(input(prompt))
      if empty(instruction) && empty(snippet)
        return
      endif
    endif

    var payload = format.FormatAsk(loc, instruction, snippet)
    if empty(payload)
      return
    endif

    target.Resolve((block_id: string) => {
      SendPayload(block_id, payload, true)
    })
  })
enddef

export def Focus()
  RunGuarded(() => {
    target.Resolve((block_id: string) => {
      cli.Focus(block_id)
    })
  })
enddef

export def Capture()
  RunGuarded(() => {
    target.Resolve((block_id: string) => {
      var output = cli.Capture(block_id)
      var lines = split(output, "\n", true)
      if !empty(lines) && empty(lines[-1])
        remove(lines, -1)
      endif

      botright new
      setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted
      setlocal modifiable
      setline(1, empty(lines) ? [''] : lines)
      setlocal nomodifiable
      silent! execute 'file rex://capture/' .. target.ShortId(block_id)
    })
  })
enddef

export def Split(focus_new: bool, args: string)
  RunGuarded(() => {
    var cmd = format.SplitArgs(args)
    var opts = {direction: get(g:, 'rex_split_direction', 'right'), focus: focus_new, anchor: target.SelfBlockId(), cwd: getcwd()}
    var res = cli.Split(cmd, opts)
    var ids = get(res, 'block_ids', [])
    if type(ids) == v:t_list && !empty(ids)
      target.Set(ids[0])
      echom 'rex.vim: split created and targeted ' .. target.ShortId(ids[0])
    endif
  })
enddef

export def RunRaw(args: string)
  RunGuarded(() => {
    var tokens = format.SplitArgs(args)
    if empty(tokens)
      throw 'rex.vim: missing rex subcommand'
    endif
    var out = trim(cli.RunChecked(tokens))
    if !empty(out)
      echom out
    endif
  })
enddef

export def CompleteTarget(arglead: string, cmdline: string, cursorpos: number): list<string>
  return target.Complete(arglead, cmdline, cursorpos)
enddef

export def CompleteSubcommand(arglead: string, _cmdline: string, _cursorpos: number): list<string>
  return filter(copy(KNOWN_SUBCOMMANDS), (_, cmd) => stridx(cmd, arglead) == 0)
enddef

export def CompleteKey(arglead: string, _cmdline: string, _cursorpos: number): list<string>
  return filter(copy(COMMON_KEYS), (_, key) => stridx(key, arglead) == 0)
enddef
