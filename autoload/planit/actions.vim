vim9script
# planit.vim - structural edits on a plan buffer
#
# Every function takes a buffer number and a line number so the same code
# serves the plan buffer under the cursor and remote edits from the dashboard.

import './config.vim'
import './date.vim'
import './parse.vim'

def Lines(buf: number): list<string>
  return getbufline(buf, 1, '$')
enddef

def Text(buf: number, lnum: number): string
  var l = getbufline(buf, lnum)
  return empty(l) ? '' : l[0]
enddef

def LastLnum(buf: number): number
  return len(getbufline(buf, 1, '$'))
enddef

export def IsHead(text: string): bool
  return parse.IsHeadline(text)
enddef

# The heading that owns `lnum` (the line itself when it is a heading), or 0.
export def HeadAt(buf: number, lnum: number): number
  var lines = Lines(buf)
  var l = min([lnum, len(lines)])
  while l >= 1
    if parse.IsHeadline(lines[l - 1])
      return l
    endif
    l -= 1
  endwhile
  return 0
enddef

export def SubtreeEnd(buf: number, lnum: number): number
  var lines = Lines(buf)
  var level = parse.HeadlineLevel(lines[lnum - 1])
  for l in range(lnum + 1, len(lines))
    var lv = parse.HeadlineLevel(lines[l - 1])
    if lv > 0 && lv <= level
      return l - 1
    endif
  endfor
  return len(lines)
enddef

# last non-blank line in [from, to]
def Trim(buf: number, from: number, to: number): number
  var lines = Lines(buf)
  var l = to
  while l > from && lines[l - 1] =~ '^\s*$'
    l -= 1
  endwhile
  return l
enddef

# last non-blank line of a heading's own text, before its first child
export def BodyEnd(buf: number, head: number): number
  var lines = Lines(buf)
  var l = head + 1
  while l <= len(lines) && !parse.IsHeadline(lines[l - 1])
    l += 1
  endwhile
  return Trim(buf, head, l - 1)
enddef

def Get(buf: number, lnum: number): dict<any>
  return parse.ParseHeadline(Text(buf, lnum))
enddef

def Put(buf: number, lnum: number, h: dict<any>)
  setbufline(buf, lnum, parse.FormatHeadline(h))
enddef

def Now(): string
  return date.Format(date.Today()) .. ' ' .. strftime('%H:%M')
enddef

# ------------------------------------------------------------------ heading

export def SetState(buf: number, lnum: number, state: string)
  var h = Get(buf, lnum)
  if empty(h)
    return
  endif
  var was_done = h.state != '' && config.IsDone(h.state)
  var now_done = state != '' && config.IsDone(state)
  h.state = state
  Put(buf, lnum, h)
  if now_done && !was_done
    SetStamp(buf, lnum, 'closed', '[' .. Now() .. ']')
  elseif !now_done
    SetStamp(buf, lnum, 'closed', '')
  endif
enddef

# no state -> TODO -> DONE -> TODO
export def Toggle(buf: number, lnum: number)
  var h = Get(buf, lnum)
  if empty(h)
    return
  endif
  if h.state == ''
    SetState(buf, lnum, config.TodoState())
  elseif config.IsDone(h.state)
    SetState(buf, lnum, config.TodoState())
  else
    SetState(buf, lnum, config.DoneState())
  endif
enddef

export def SetPriority(buf: number, lnum: number, priority: string)
  var h = Get(buf, lnum)
  if !empty(h)
    h.priority = priority
    Put(buf, lnum, h)
  endif
enddef

export def SetTags(buf: number, lnum: number, tags: list<string>)
  var h = Get(buf, lnum)
  if !empty(h)
    h.tags = tags
    Put(buf, lnum, h)
  endif
enddef

export def SetTitle(buf: number, lnum: number, title: string)
  var h = Get(buf, lnum)
  if !empty(h)
    h.title = title
    Put(buf, lnum, h)
  endif
enddef

# Set (or with an empty stamp, remove) one entry of the planning line that
# follows the heading. The line is created and removed as needed.
export def SetStamp(buf: number, lnum: number, key: string, stamp: string)
  var h = Get(buf, lnum)
  if empty(h)
    return
  endif
  var next = Text(buf, lnum + 1)
  var has = lnum < LastLnum(buf) && parse.IsPlanning(next)
  var p = has ? parse.ParsePlanning(next) : {}
  if stamp == ''
    if has_key(p, key)
      remove(p, key)
    endif
  else
    p[key] = stamp
  endif
  var indent = has ? matchstr(next, '^\s*') : repeat(' ', h.level + 1)
  if has && empty(p)
    deletebufline(buf, lnum + 1)
  elseif has
    setbufline(buf, lnum + 1, parse.FormatPlanning(p, indent))
  elseif !empty(p)
    appendbufline(buf, lnum, parse.FormatPlanning(p, indent))
  endif
enddef

# key is 'scheduled' or 'deadline'; date.NONE removes it
export def SetDate(buf: number, lnum: number, key: string, days: number)
  SetStamp(buf, lnum, key, date.Valid(days) ? '<' .. date.Format(days) .. '>' : '')
enddef

# Insert a new heading and return its line number.
#   how: 'sibling' (same level, after the subtree), 'child' (last child),
#        'top' (level 1 at the end of the file)
export def AddHeading(buf: number, lnum: number, how: string, title: string, state = ''): number
  var level = 1
  var after = 0
  if how == 'top' || lnum == 0
    after = Trim(buf, 0, LastLnum(buf))
  else
    level = parse.HeadlineLevel(Text(buf, lnum)) + (how == 'child' ? 1 : 0)
    after = Trim(buf, lnum, SubtreeEnd(buf, lnum))
  endif
  var text = parse.FormatHeadline({level: level, state: state, title: title})
  if after == 0 && LastLnum(buf) == 1 && Text(buf, 1) == ''
    setbufline(buf, 1, text)
    return 1
  endif
  if level == 1 && after > 0
    appendbufline(buf, after, ['', text])
    return after + 2
  endif
  appendbufline(buf, after, text)
  return after + 1
enddef

export def DeleteSubtree(buf: number, lnum: number)
  deletebufline(buf, lnum, SubtreeEnd(buf, lnum))
enddef

# Promote (delta -1) or demote (delta 1) a heading with its whole subtree.
export def Shift(buf: number, lnum: number, delta: number): bool
  var level = parse.HeadlineLevel(Text(buf, lnum))
  if level + delta < 1
    return false
  endif
  for l in range(lnum, SubtreeEnd(buf, lnum))
    var text = Text(buf, l)
    var lv = parse.HeadlineLevel(text)
    if lv > 0
      setbufline(buf, l, repeat('*', lv + delta) .. strpart(text, lv))
    endif
  endfor
  return true
enddef

# Swap a subtree with its previous (dir < 0) or next sibling. Returns the new
# line of the heading, or 0 when there is nothing to swap with.
export def Move(buf: number, lnum: number, dir: number): number
  var lines = Lines(buf)
  var level = parse.HeadlineLevel(lines[lnum - 1])
  var end = SubtreeEnd(buf, lnum)
  if dir < 0
    var l = lnum - 1
    while l >= 1
      var lv = parse.HeadlineLevel(lines[l - 1])
      if lv > 0 && lv <= level
        break
      endif
      l -= 1
    endwhile
    if l < 1 || parse.HeadlineLevel(lines[l - 1]) != level
      return 0
    endif
    var block = lines[lnum - 1 : end - 1] + lines[l - 1 : lnum - 2]
    setbufline(buf, l, block)
    return l
  endif
  if end >= len(lines) || parse.HeadlineLevel(lines[end]) != level
    return 0
  endif
  var nend = SubtreeEnd(buf, end + 1)
  var block = lines[end : nend - 1] + lines[lnum - 1 : end - 1]
  setbufline(buf, lnum, block)
  return lnum + (nend - end)
enddef

# Move a subtree under another heading (possibly in another buffer) as its
# last child, adjusting heading levels.
export def Refile(sbuf: number, slnum: number, dbuf: number, dlnum: number): bool
  var send = SubtreeEnd(sbuf, slnum)
  if sbuf == dbuf && dlnum >= slnum && dlnum <= send
    return false
  endif
  var delta = parse.HeadlineLevel(Text(dbuf, dlnum)) + 1 - parse.HeadlineLevel(Text(sbuf, slnum))
  var block = mapnew(getbufline(sbuf, slnum, Trim(sbuf, slnum, send)), (_, text) => {
    var lv = parse.HeadlineLevel(text)
    return lv > 0 ? repeat('*', lv + delta) .. strpart(text, lv) : text
  })
  var after = Trim(dbuf, dlnum, SubtreeEnd(dbuf, dlnum))
  if sbuf == dbuf && after > send
    appendbufline(dbuf, after, block)
    deletebufline(sbuf, slnum, send)
  else
    deletebufline(sbuf, slnum, send)
    appendbufline(dbuf, after, block)
  endif
  return true
enddef

# ---------------------------------------------------------------- checklist

# Add a checklist item: below the current item, or at the end of the
# heading's own text. Returns the new line number.
export def AddCheckbox(buf: number, lnum: number, text: string): number
  var cb = parse.ParseCheckbox(Text(buf, lnum))
  if !empty(cb)
    appendbufline(buf, lnum, parse.FormatCheckbox({indent: cb.indent, bullet: cb.bullet, mark: ' ', text: text}))
    return lnum + 1
  endif
  var head = HeadAt(buf, lnum)
  var item = '- [ ] ' .. text
  if head == 0
    appendbufline(buf, lnum, item)
    return lnum + 1
  endif
  var after = BodyEnd(buf, head)
  appendbufline(buf, after, repeat(' ', parse.HeadlineLevel(Text(buf, head)) + 1) .. item)
  return after + 1
enddef

export def SetCheckbox(buf: number, lnum: number, mark: string)
  var cb = parse.ParseCheckbox(Text(buf, lnum))
  if !empty(cb)
    cb.mark = mark
    setbufline(buf, lnum, parse.FormatCheckbox(cb))
  endif
enddef

export def ToggleCheckbox(buf: number, lnum: number)
  var cb = parse.ParseCheckbox(Text(buf, lnum))
  if !empty(cb)
    SetCheckbox(buf, lnum, cb.mark == ' ' ? 'x' : ' ')
  endif
enddef

# Turn a checklist item into a child task of its heading.
export def CheckboxToTask(buf: number, lnum: number): number
  var cb = parse.ParseCheckbox(Text(buf, lnum))
  var head = HeadAt(buf, lnum)
  if empty(cb) || head == 0
    return 0
  endif
  var state = cb.mark == ' ' ? config.TodoState() : config.DoneState()
  deletebufline(buf, lnum)
  return AddHeading(buf, head, 'child', cb.text, state)
enddef

export def DeleteLine(buf: number, lnum: number)
  deletebufline(buf, lnum)
enddef

# ------------------------------------------------------------------- saving

# Write a buffer that was changed by an action. Buffers that are not shown
# in any window (edited from the dashboard) are always written so nothing is
# left dangling; visible ones follow g:planit_autosave.
export def Save(buf: number)
  if !getbufvar(buf, '&modified') || getbufvar(buf, '&buftype') != '' || bufname(buf) == ''
    return
  endif
  var wins = win_findbuf(buf)
  if !empty(wins)
    if config.Autosave()
      win_execute(wins[0], 'silent! update')
    endif
    return
  endif
  var cur = win_getid()
  execute 'silent noautocmd keepalt keepjumps botright sbuffer ' .. buf
  silent! update
  noautocmd close
  win_gotoid(cur)
enddef

# ------------------------------------------------------------ insert <CR>

# Continue checklists and bullet lists on <Enter>; an empty item ends the list.
export def ContinueList(): string
  if pumvisible()
    return "\<C-y>"
  endif
  var text = getline('.')
  if col('.') <= len(text)
    return "\<CR>"
  endif
  var cb = parse.ParseCheckbox(text)
  if !empty(cb)
    return trim(cb.text) == '' ? "\<C-o>0\<C-o>\"_D" : "\<CR>" .. cb.bullet .. ' [ ] '
  endif
  var bl = parse.ParseBullet(text)
  if !empty(bl)
    return trim(bl.text) == '' ? "\<C-o>0\<C-o>\"_D" : "\<CR>" .. bl.bullet .. ' '
  endif
  return "\<CR>"
enddef
