vim9script
# planit.vim - reading and writing the org-style plan format
#
#   * Heading                                   level 1
#   ** TODO [#A] Write the intro  :docs:work:   task, priority and tags
#      SCHEDULED: <2026-12-08 Tue> DEADLINE: <2026-12-10 Thu>
#      CLOSED: [2026-12-08 Tue 09:30]
#      - [ ] a checklist item                   also [x] done, [-] won't, [>] moved

import './config.vim'
import './date.vim'

const PLANNING_KEYS = ['scheduled', 'deadline', 'closed']

export def IsHeadline(text: string): bool
  return text =~ '^\*\+\s'
enddef

export def HeadlineLevel(text: string): number
  return len(matchstr(text, '^\*\+\ze\s'))
enddef

export def ParseHeadline(text: string): dict<any>
  var m = matchlist(text, '^\(\*\+\)\s\+\(.\{-}\)\s*$')
  if empty(m)
    return {}
  endif
  var rest = m[2]
  var h: dict<any> = {level: len(m[1]), state: '', priority: '', title: '', tags: []}

  # the original plugin wrote "** TODO: title", accept the colon
  var kw = matchlist(rest, '^\(\u\+\):\?\%(\s\+\|$\)')
  if !empty(kw) && index(config.StateNames(), kw[1]) >= 0
    h.state = kw[1]
    rest = strpart(rest, len(kw[0]))
  endif

  var pr = matchlist(rest, '^\[#\([A-Z0-9]\)\]\%(\s\+\|$\)')
  if !empty(pr)
    h.priority = pr[1]
    rest = strpart(rest, len(pr[0]))
  endif

  var tg = matchlist(rest, '^\(.\{-}\)\%(^\|\s\+\)\(:\%([^:[:space:]]\+:\)\+\)$')
  if !empty(tg)
    h.tags = split(tg[2], ':')
    rest = tg[1]
    # remember where aligned tags started so rewriting keeps the column
    var col = strdisplaywidth(matchstr(text, '^.*\ze' .. '\V' .. escape(tg[2], '\') .. '\m\s*$'))
    if col > strdisplaywidth(substitute(text, '\s*' .. '\V' .. escape(tg[2], '\') .. '\m\s*$', '', '')) + 1
      h.tagcol = col
    endif
  endif
  h.title = trim(rest)
  return h
enddef

export def FormatHeadline(h: dict<any>): string
  var parts = [repeat('*', h.level)]
  if get(h, 'state', '') != ''
    add(parts, h.state)
  endif
  if get(h, 'priority', '') != ''
    add(parts, '[#' .. h.priority .. ']')
  endif
  if get(h, 'title', '') != ''
    add(parts, h.title)
  endif
  var text = join(parts, ' ')
  if !empty(get(h, 'tags', []))
    var tags = ':' .. join(h.tags, ':') .. ':'
    var pad = get(h, 'tagcol', 0) - strdisplaywidth(text)
    text ..= repeat(' ', max([1, pad])) .. tags
  endif
  return text
enddef

export def IsPlanning(text: string): bool
  return text =~ '^\s*\%(CLOSED\|SCHEDULED\|DEADLINE\):'
enddef

# {scheduled: '<2026-12-08 Tue>', deadline: ..., closed: '[...]'}
export def ParsePlanning(text: string): dict<string>
  var p: dict<string> = {}
  if !IsPlanning(text)
    return p
  endif
  for key in PLANNING_KEYS
    var stamp = matchstr(text, '\C' .. toupper(key) .. ':\s*\zs[[<][^]>]*[]>]')
    if stamp != ''
      p[key] = stamp
    endif
  endfor
  return p
enddef

export def FormatPlanning(p: dict<string>, indent: string): string
  var parts = []
  for key in PLANNING_KEYS
    if has_key(p, key)
      add(parts, toupper(key) .. ': ' .. p[key])
    endif
  endfor
  return indent .. join(parts, ' ')
enddef

export def StampDays(stamp: string): number
  return stamp == '' ? date.NONE : date.ParseIso(stamp)
enddef

# - [ ] text, + [x] text, 1. [-] text, and indented "* [>] text"
export def ParseCheckbox(text: string): dict<any>
  var m = matchlist(text, '^\(\s*\)\([-+]\|\d\+[.)]\|\s\@<=\*\)\s\+\[\([ xX>-]\)\]\%(\s\(.*\)\)\?$')
  if empty(m)
    return {}
  endif
  return {indent: m[1], bullet: m[2], mark: m[3] ==# 'X' ? 'x' : m[3], text: m[4]}
enddef

export def FormatCheckbox(cb: dict<any>): string
  return cb.indent .. cb.bullet .. ' [' .. cb.mark .. '] ' .. cb.text
enddef

export def CheckboxClosed(mark: string): bool
  return mark != ' '
enddef

# - text / + text plain list item
export def ParseBullet(text: string): dict<any>
  var m = matchlist(text, '^\(\s*\)\([-+]\)\s\+\(.*\)$')
  if empty(m) || !empty(ParseCheckbox(text))
    return {}
  endif
  return {indent: m[1], bullet: m[2], text: m[3]}
enddef

# Parse a whole file into a flat list of headings with structure attached:
#   lnum, end (last line of the subtree), parent (index or -1), path (titles
#   of the ancestors), scheduled/deadline/closed stamps, and progress counts
#   (children tasks and checklist items).
export def ParseLines(lines: list<string>): list<dict<any>>
  var heads: list<dict<any>> = []
  var stack: list<number> = []
  var lnum = 0
  for text in lines
    lnum += 1
    if IsHeadline(text)
      var h = ParseHeadline(text)
      while !empty(stack) && heads[stack[-1]].level >= h.level
        heads[remove(stack, -1)].end = lnum - 1
      endwhile
      h.lnum = lnum
      h.end = len(lines)
      h.parent = empty(stack) ? -1 : stack[-1]
      h.path = h.parent < 0 ? [] : heads[h.parent].path + [heads[h.parent].title]
      h.scheduled = ''
      h.deadline = ''
      h.closed = ''
      h.total_children = 0
      h.done_children = 0
      h.total_boxes = 0
      h.done_boxes = 0
      if h.parent >= 0 && h.state != ''
        heads[h.parent].total_children += 1
        if config.IsDone(h.state)
          heads[h.parent].done_children += 1
        endif
      endif
      add(stack, len(heads))
      add(heads, h)
      continue
    endif
    if empty(stack)
      continue
    endif
    var cur = heads[stack[-1]]
    if lnum == cur.lnum + 1 && IsPlanning(text)
      extend(cur, ParsePlanning(text))
      continue
    endif
    var cb = ParseCheckbox(text)
    if !empty(cb)
      cur.total_boxes += 1
      if CheckboxClosed(cb.mark)
        cur.done_boxes += 1
      endif
    endif
  endfor
  return heads
enddef

# every :tag: used in the given lines
export def Tags(lines: list<string>): list<string>
  var seen: dict<bool> = {}
  for text in lines
    if IsHeadline(text)
      for t in ParseHeadline(text).tags
        seen[t] = true
      endfor
    endif
  endfor
  return sort(keys(seen))
enddef
