vim9script

import autoload 'rex/format.vim'

def CleanupFormatGlobals()
  unlet! g:rex_path_mode g:rex_file_format g:rex_line_format g:rex_range_format
enddef

def g:Test_format_resolve_path()
  try
    assert_equal('', format.ResolvePath(''))
    var rel = format.ResolvePath(getcwd() .. '/autoload/rex.vim', 'relative')
    assert_equal('autoload/rex.vim', rel)
    var abs = format.ResolvePath('autoload/rex.vim', 'absolute')
    assert_equal(getcwd() .. '/autoload/rex.vim', abs)
  finally
    CleanupFormatGlobals()
  endtry
enddef

def g:Test_format_location_variants_and_special_chars()
  try
    assert_equal('', format.FormatLocation('', 1, 2))
    assert_equal('@src/app.vim', format.FormatLocation('src/app.vim'))
    assert_equal('@src/app.vim:12', format.FormatLocation('src/app.vim', 12))
    assert_equal('@src/app.vim:12', format.FormatLocation('src/app.vim', 12, 12))
    assert_equal('@src/app.vim:12-20', format.FormatLocation('src/app.vim', 12, 20))
    assert_equal('@src/app.vim:12-20', format.FormatLocation('src/app.vim', 20, 12))

    # '&' and '\' in file names must be preserved verbatim.
    assert_equal('@a&b\c.vim:3', format.FormatLocation('a&b\c.vim', 3))

    g:rex_range_format = '{path}#L{start}-L{end}'
    assert_equal('src/app.vim#L4-L9', format.FormatLocation('src/app.vim', 4, 9))
  finally
    CleanupFormatGlobals()
  endtry
enddef

def g:Test_format_extract_text_line_range_and_visual()
  enew!
  setline(1, ['alpha beta', 'gamma delta', 'あいうえお'])
  cursor(2, 1)
  assert_equal('gamma delta', format.ExtractText(2, 2, 0))
  assert_equal("alpha beta\ngamma delta", format.ExtractText(1, 2, 2))

  # Simulate characterwise visual selection of 'いう' on line 3.
  setpos("'<", [0, 3, 4, 0])
  setpos("'>", [0, 3, 7, 0])
  feedkeys("ggve\<Esc>", 'xt')
  setpos("'<", [0, 3, 4, 0])
  setpos("'>", [0, 3, 7, 0])
  assert_equal('いう', format.ExtractText(3, 3, 2))
  bwipeout!
enddef

def g:Test_format_snippet_handles_backticks()
  var s1 = format.FormatSnippet('@foo.vim:1-2', "echo 1\necho 2", 'vim')
  assert_equal("@foo.vim:1-2\n```vim\necho 1\necho 2\n```", s1)

  var s2 = format.FormatSnippet('', "```js\n1\n```", 'markdown')
  assert_equal("````markdown\n```js\n1\n```\n````", s2)
enddef

def g:Test_format_ask()
  assert_equal('@a.vim:10 explain this', format.FormatAsk('@a.vim:10', '  explain this  '))
  assert_equal('just ask', format.FormatAsk('', 'just ask'))
  assert_equal("@a.vim:10\n```vim\ncode\n```\n\nfix bug", format.FormatAsk('@a.vim:10', 'fix bug', "@a.vim:10\n```vim\ncode\n```"))
  assert_equal("@a.vim:10\n```vim\ncode\n```", format.FormatAsk('@a.vim:10', '', "@a.vim:10\n```vim\ncode\n```"))
enddef

def g:Test_format_wrap_bracketed_paste_sanitizes_end_sequence()
  var wrapped = format.WrapBracketedPaste("line1\n\x1b[201~injected")
  assert_equal("\x1b[200~line1\ninjected\x1b[201~", wrapped)
enddef

def g:Test_format_split_args()
  assert_equal([], format.SplitArgs('   '))
  assert_equal(['ls', '--json'], format.SplitArgs('  ls   --json  '))
  assert_equal(['send', '-b', 'b1', 'hello world'], format.SplitArgs("send -b b1 'hello world'"))
  assert_equal(['send', 'a "b" c', 'x y'], format.SplitArgs('send "a \"b\" c" x\ y'))
enddef
