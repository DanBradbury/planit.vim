vim9script
# planit.vim - plan buffer settings

if exists('b:did_ftplugin')
  finish
endif
b:did_ftplugin = 1

import autoload 'planit/actions.vim'
import autoload 'planit/menu.vim'
import autoload 'planit/render.vim'

setlocal conceallevel=2 concealcursor=nc
setlocal foldmethod=expr foldexpr=planit#fold#Expr() foldtext=planit#fold#Text()
setlocal foldlevel=99 foldcolumn=0
&l:fillchars = (&fillchars == '' ? '' : &fillchars .. ',') .. 'fold: '
setlocal autoindent linebreak breakindent nolist
setlocal comments= commentstring=#\ %s formatoptions-=ro
setlocal suffixesadd+=.plan

render.Highlights()

nnoremap <buffer> <silent> <CR> <ScriptCmd>menu.OnEnter()<CR>
inoremap <buffer> <silent> <expr> <CR> actions.ContinueList()
if empty(get(g:, 'planit_no_mappings', 0))
  # optional extras, everything is also reachable from the <Enter> menu
  nnoremap <buffer> <silent> <Tab> za
  nnoremap <buffer> <silent> <S-Tab> <ScriptCmd>&l:foldlevel = &l:foldlevel > 0 ? 0 : 99<CR>
endif

augroup planit_buffer
  autocmd! * <buffer>
  autocmd BufEnter,InsertLeave,TextChanged <buffer> render.Schedule(str2nr(expand('<abuf>')))
  autocmd TextChangedI <buffer> render.Schedule(str2nr(expand('<abuf>')))
augroup END
render.Schedule(bufnr())

b:undo_ftplugin = 'setlocal conceallevel< concealcursor< foldmethod< foldexpr< foldtext< foldlevel<'
  .. ' foldcolumn< fillchars< autoindent< linebreak< breakindent< list< comments< commentstring<'
  .. ' formatoptions< suffixesadd<'
  .. ' | silent! nunmap <buffer> <CR> | silent! iunmap <buffer> <CR>'
  .. ' | silent! nunmap <buffer> <Tab> | silent! nunmap <buffer> <S-Tab>'
  .. ' | silent! autocmd! planit_buffer * <buffer>'
