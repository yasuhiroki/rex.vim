vim9script

export def ResolvePath(bufname: string, mode: string = ''): string
  if empty(bufname)
    return ''
  endif
  var resolved_mode = empty(mode) ? get(g:, 'rex_path_mode', 'relative') : mode
  if resolved_mode == 'absolute'
    return fnamemodify(bufname, ':p')
  endif
  return fnamemodify(bufname, ':.')
enddef

def ReplacePlaceholder(tmpl: string, placeholder: string, value: string): string
  # Lambda replacement prevents '&', '\', and '~' in paths from acting as regex backreferences.
  return substitute(tmpl, placeholder, (_) => value, 'g')
enddef

export def FormatLocation(path: string, start_line: number = 0, end_line: number = 0): string
  if empty(path)
    return ''
  endif
  if start_line <= 0
    var tmpl = get(g:, 'rex_file_format', '@{path}')
    return ReplacePlaceholder(tmpl, '{path}', path)
  endif

  var s = start_line
  var e = end_line
  if e > 0 && e < s
    var tmp = s
    s = e
    e = tmp
  endif

  if e <= 0 || e == s
    var tmpl = get(g:, 'rex_line_format', '@{path}:{line}')
    var out = ReplacePlaceholder(tmpl, '{path}', path)
    return ReplacePlaceholder(out, '{line}', string(s))
  endif

  var tmpl = get(g:, 'rex_range_format', '@{path}:{start}-{end}')
  var out = ReplacePlaceholder(tmpl, '{path}', path)
  out = ReplacePlaceholder(out, '{start}', string(s))
  return ReplacePlaceholder(out, '{end}', string(e))
enddef

export def ExtractText(line1: number, line2: number, rng: number): string
  if rng == 0
    return getline(line('.'))
  endif
  if rng == 2 && line1 == line("'<") && line2 == line("'>") && !empty(visualmode()) && exists('*getregion')
    return join(getregion(getpos("'<"), getpos("'>"), {type: visualmode()}), "\n")
  endif
  return join(getline(line1, line2), "\n")
enddef

def ComputeFence(text: string): string
  var max_run = 0
  var idx = 0
  while true
    var m = match(text, '`\+', idx)
    if m < 0
      break
    endif
    var end_pos = matchend(text, '`\+', m)
    var run_len = end_pos - m
    if run_len > max_run
      max_run = run_len
    endif
    idx = end_pos
  endwhile
  var fence_len = max_run >= 3 ? max_run + 1 : 3
  return repeat('`', fence_len)
enddef

export def FormatSnippet(location: string, text: string, filetype: string = ''): string
  var fence = ComputeFence(text)
  var block = fence .. filetype .. "\n" .. text .. "\n" .. fence
  if empty(location)
    return block
  endif
  return location .. "\n" .. block
enddef

export def FormatAsk(location: string, instruction: string, snippet: string = ''): string
  var trimmed = trim(instruction)
  if !empty(snippet)
    return empty(trimmed) ? snippet : snippet .. "\n\n" .. trimmed
  endif
  var parts: list<string> = []
  if !empty(location)
    add(parts, location)
  endif
  if !empty(trimmed)
    add(parts, trimmed)
  endif
  return join(parts, ' ')
enddef

export def WrapBracketedPaste(text: string): string
  # Strip embedded end-of-paste markers so pasted text cannot break out of bracketed paste prematurely.
  var sanitized = substitute(text, '\V' .. "\x1b[201~", '', 'g')
  return "\x1b[200~" .. sanitized .. "\x1b[201~"
enddef

export def SplitArgs(cmdline: string): list<string>
  var tokens: list<string> = []
  var current = ''
  var in_token = false
  var quote = ''
  var escaped = false

  for i in range(strlen(cmdline))
    var ch = cmdline[i]
    if escaped
      current ..= ch
      in_token = true
      escaped = false
    elseif quote == "'"
      if ch == "'"
        quote = ''
      else
        current ..= ch
      endif
    elseif quote == '"'
      if ch == '"'
        quote = ''
      elseif ch == '\'
        escaped = true
      else
        current ..= ch
      endif
    elseif ch == '\'
      escaped = true
      in_token = true
    elseif ch == "'" || ch == '"'
      quote = ch
      in_token = true
    elseif ch =~ '\s'
      if in_token
        add(tokens, current)
        current = ''
        in_token = false
      endif
    else
      current ..= ch
      in_token = true
    endif
  endfor

  if escaped
    current ..= '\'
  endif
  if in_token
    add(tokens, current)
  endif
  return tokens
enddef
