vim9script
# planit.vim - org-style planning for Vim, driven from one key: <Enter>
# Maintainer: Dan Bradbury

if exists('g:loaded_planit') || v:version < 900
  finish
endif
g:loaded_planit = 1

import autoload 'planit/dashboard.vim'
import autoload 'planit/menu.vim'
import autoload 'planit/render.vim'
import autoload 'planit/store.vim'
import autoload 'planit/actions.vim'
import autoload 'planit/config.vim'

command! -bar Planit dashboard.Open()
command! -bar PlanitMenu menu.OnEnter()
command! -bar PlanitToday menu.OpenToday()
command! -bar PlanitSearch menu.SearchTasks()
command! -bar PlanitJump menu.JumpToHeading(false)
command! -bar PlanitFiles menu.OpenFile()
command! -nargs=* PlanitCapture menu.Capture(<q-args>)
command! -bar PlanitToggle ToggleHere()

def ToggleHere()
  var head = actions.HeadAt(bufnr(), line('.'))
  if head > 0
    actions.Toggle(bufnr(), head)
    render.Schedule(bufnr())
  endif
enddef

def AutoSave()
  if config.Autosave() && &modified && &buftype == '' && expand('%') != ''
    silent! update
  endif
enddef

augroup planit
  autocmd!
  autocmd BufReadPost,BufWritePost *.plan,*.planit store.Register(expand('<afile>:p'))
  autocmd CursorHold,CursorHoldI,BufLeave *.plan,*.planit AutoSave()
  autocmd ColorScheme * render.Highlights()
augroup END
