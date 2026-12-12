# rex.vim

Vim9 script plugin for operating [Rex](https://www.superlogical.com/rex) from Vim.

Designed for sending active file paths, line numbers, visual selections, fenced code snippets, and instructions to AI coding agents (such as Claude Code or `agy`) running in another Rex pane via `rex send` and `rex send-key`.

## Requirements

- Vim 9.0+ (`+vim9script`; Vim 9.1+ recommended for characterwise visual extraction with `getregion()`)
- [`rex`](https://www.superlogical.com/rex) CLI installed and accessible in `$PATH`

## Installation

Using `vim-plug`:

```vim
Plug 'yasuhiroki/rex.vim'
```

Using Vim's built-in package support:

```sh
git clone https://github.com/yasuhiroki/rex.vim ~/.vim/pack/plugins/start/rex.vim
```

## Quick Start (Claude Code / agy)

1. Open an agent in a split beside Vim (keeps focus in Vim and pins the new pane as the target):

```vim
:RexSplit claude
" or:
:RexSplit agy
```

2. Or select an existing Rex pane (if Vim has a single sibling terminal pane in the same window, it is auto-selected automatically):

```vim
:RexTarget
```

3. Send context from your current buffer or visual selection:

- `:RexSendFile` — sends `@path/to/file` (without pressing Enter)
- `:'<,'>RexSendLine` — sends `@path/to/file:10-24`
- `:'<,'>RexSendText` — sends the selected text verbatim (auto-wraps multiline text in bracketed paste when the target terminal has mode 2004 active)
- `:'<,'>RexSendSnippet` — sends `@path/to/file:10-24` plus a Markdown fenced code block
- `:'<,'>RexAsk explain this logic` — sends `@path/to/file:10-24 explain this logic` and presses Enter
- `:'<,'>RexAsk! refactor this` — sends the fenced snippet + instruction and presses Enter

Add `!` to `:RexSend`, `:RexSendFile`, `:RexSendLine`, `:RexSendText`, or `:RexSendSnippet` to also send `enter` via `rex send-key`.

## Commands

| Command | Description |
| :--- | :--- |
| `:RexTarget[!] [id\|-]` | Pick target pane (`!` searches all sessions), pin `id`, or clear (`-`) |
| `:RexStatus` | Show current `$REX_BLOCK` and target block |
| `:RexSend[!] {text}` | Send raw text (`!` presses `enter`) |
| `:RexSendKey {key}...` | Send one or more Rex keys (e.g., `ctrl+c enter`) |
| `:[range]RexSendFile[!]` | Send file path (or `path:start-end` with range) |
| `:[range]RexSendLine[!]` | Send `path:line` or `path:start-end` |
| `:[range]RexSendText[!]` | Send current line or visual selection text |
| `:[range]RexSendSnippet[!]` | Send location + fenced Markdown code block |
| `:[range]RexAsk[!] [prompt]` | Send location (or snippet with `!`) + instruction and press `enter` |
| `:RexFocus` | Focus the target pane |
| `:RexCapture` | Open target pane output in a scratch split buffer |
| `:RexSplit[!] [cmd...]` | Split beside Vim (`!` moves focus) and pin new pane |
| `:Rex {subcmd} [args...]` | Run any `rex` subcommand |

## Recommended Keymaps

No default keymaps are created. Map `<Plug>` targets in `~/.vim/vimrc`:

```vim
nmap <leader>rt <Plug>(rex-target)
nmap <leader>rf <Plug>(rex-send-file)
nmap <leader>rl <Plug>(rex-send-line)
xmap <leader>rl <Plug>(rex-send-line)
xmap <leader>rx <Plug>(rex-send-text)
xmap <leader>rs <Plug>(rex-send-snippet)
nmap <leader>ra <Plug>(rex-ask)
xmap <leader>ra <Plug>(rex-ask)
xmap <leader>rA <Plug>(rex-ask-snippet)
nmap <leader>rc <Plug>(rex-capture)
nmap <leader>ro <Plug>(rex-focus)
nmap <leader>r<CR> <Plug>(rex-send-enter)
nmap <leader>rk <Plug>(rex-send-interrupt)
```

## Configuration

| Variable | Default | Description |
| :--- | :--- | :--- |
| `g:rex_bin` | `'rex'` | Path to the `rex` binary |
| `g:rex_server` | `''` | Server passed via `-S` |
| `g:rex_client` | `''` | Client passed via `-C` |
| `g:rex_timeout` | `''` | Timeout passed via `--timeout` |
| `g:rex_target` | `''` | Fallback target block ID |
| `g:rex_auto_select_sibling` | `v:true` | Auto-select sole sibling terminal pane in the same window |
| `g:rex_use_popup` | `v:true` | Use `popup_menu()` for `:RexTarget` |
| `g:rex_path_mode` | `'relative'` | `'relative'` or `'absolute'` |
| `g:rex_file_format` | `'@{path}'` | Format for file references |
| `g:rex_line_format` | `'@{path}:{line}'` | Format for single-line references |
| `g:rex_range_format` | `'@{path}:{start}-{end}'` | Format for line-range references |
| `g:rex_bracketed_paste` | `'auto'` | `'auto'`, `'always'`, or `'never'` for multiline `rex send` |
| `g:rex_split_direction` | `'right'` | Split direction for `:RexSplit` |

See `:help rex` for full details.

## Running Tests

```sh
vim --clean -Nu NONE --not-a-term -es -S test/run.vim
```
