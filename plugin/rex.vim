vim9script

if exists('g:loaded_rex') || !has('vim9script')
  finish
endif
g:loaded_rex = 1

import autoload 'rex.vim'

# In Vim9 <bang>0 expands to !0 (bool) vs 0 (number); compare <q-bang> string to avoid E1072.
command! -nargs=+ -complete=customlist,rex.CompleteSubcommand Rex rex.RunRaw(<q-args>)
command! -bang -nargs=? -complete=customlist,rex.CompleteTarget RexTarget rex.Target(<q-bang> == '!', <q-args>)
command! RexStatus rex.Status()
command! -bang -nargs=+ RexSend rex.Send(<q-bang> == '!', <q-args>)
command! -nargs=+ -complete=customlist,rex.CompleteKey RexSendKey rex.SendKey(<q-args>)
command! -bang -range RexSendFile rex.SendFile(<q-bang> == '!', <line1>, <line2>, <range>)
command! -bang -range RexSendLine rex.SendLine(<q-bang> == '!', <line1>, <line2>, <range>)
command! -bang -range RexSendText rex.SendText(<q-bang> == '!', <line1>, <line2>, <range>)
command! -bang -range RexSendSnippet rex.SendSnippet(<q-bang> == '!', <line1>, <line2>, <range>)
command! -bang -range -nargs=* RexAsk rex.Ask(<q-bang> == '!', <line1>, <line2>, <range>, <q-args>)
command! RexFocus rex.Focus()
command! RexCapture rex.Capture()
command! -bang -nargs=* RexSplit rex.Split(<q-bang> == '!', <q-args>)

nnoremap <silent> <Plug>(rex-target) <ScriptCmd>rex.Target(false, '')<CR>
nnoremap <silent> <Plug>(rex-focus) <ScriptCmd>rex.Focus()<CR>
nnoremap <silent> <Plug>(rex-capture) <ScriptCmd>rex.Capture()<CR>

nnoremap <silent> <Plug>(rex-send-file) <ScriptCmd>rex.SendFile(false, line('.'), line('.'), 0)<CR>
xnoremap <silent> <Plug>(rex-send-file) <Esc><ScriptCmd>rex.SendFile(false, line("'<"), line("'>"), 2)<CR>

nnoremap <silent> <Plug>(rex-send-line) <ScriptCmd>rex.SendLine(false, line('.'), line('.'), 1)<CR>
xnoremap <silent> <Plug>(rex-send-line) <Esc><ScriptCmd>rex.SendLine(false, line("'<"), line("'>"), 2)<CR>

nnoremap <silent> <Plug>(rex-send-text) <ScriptCmd>rex.SendText(false, line('.'), line('.'), 0)<CR>
xnoremap <silent> <Plug>(rex-send-text) <Esc><ScriptCmd>rex.SendText(false, line("'<"), line("'>"), 2)<CR>

nnoremap <silent> <Plug>(rex-send-snippet) <ScriptCmd>rex.SendSnippet(false, line('.'), line('.'), 1)<CR>
xnoremap <silent> <Plug>(rex-send-snippet) <Esc><ScriptCmd>rex.SendSnippet(false, line("'<"), line("'>"), 2)<CR>

nnoremap <silent> <Plug>(rex-ask) <ScriptCmd>rex.Ask(false, line('.'), line('.'), 0, '')<CR>
xnoremap <silent> <Plug>(rex-ask) <Esc><ScriptCmd>rex.Ask(false, line("'<"), line("'>"), 2, '')<CR>

nnoremap <silent> <Plug>(rex-ask-snippet) <ScriptCmd>rex.Ask(true, line('.'), line('.'), 1, '')<CR>
xnoremap <silent> <Plug>(rex-ask-snippet) <Esc><ScriptCmd>rex.Ask(true, line("'<"), line("'>"), 2, '')<CR>

nnoremap <silent> <Plug>(rex-send-enter) <ScriptCmd>rex.SendKey('enter')<CR>
nnoremap <silent> <Plug>(rex-send-interrupt) <ScriptCmd>rex.SendKey('ctrl+c')<CR>
