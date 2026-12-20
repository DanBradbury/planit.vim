vim9script
# planit.vim - folding by heading level

import './config.vim'
import './parse.vim'

export def Expr(): string
  var level = parse.HeadlineLevel(getline(v:lnum))
  return level > 0 ? '>' .. level : '='
enddef

export def Text(): string
  var h = parse.ParseHeadline(getline(v:foldstart))
  if empty(h)
    return getline(v:foldstart)
  endif
  var icon = h.state != '' ? config.StateIcon(h.state) : config.Icon('h' .. min([h.level, 6]))
  var parts = [repeat(' ', h.level - 1) .. icon]
  if h.state != ''
    add(parts, h.state)
  endif
  if h.priority != ''
    add(parts, '[#' .. h.priority .. ']')
  endif
  add(parts, h.title)
  var n = v:foldend - v:foldstart
  return join(parts, ' ') .. '  ' .. config.Icon('ellipsis') .. ' ' .. n .. (n == 1 ? ' line' : ' lines')
enddef
