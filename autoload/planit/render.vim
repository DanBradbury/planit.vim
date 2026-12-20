vim9script
# planit.vim - highlight groups and live decorations (progress bars, due dates)

import './config.vim'
import './date.vim'
import './parse.vim'

const DARK: dict<list<any>> = {
  blue: ['#7aa2f7', 111], cyan: ['#7dcfff', 117], purple: ['#bb9af7', 141],
  green: ['#9ece6a', 150], orange: ['#e0af68', 179], teal: ['#73daca', 79],
  red: ['#f7768e', 204], grey: ['#737aa2', 103], dim: ['#565f89', 60],
  faint: ['#3b4261', 238], fg: ['#c0caf5', 189], selbg: ['#283457', 236],
}

const LIGHT: dict<list<any>> = {
  blue: ['#2959aa', 25], cyan: ['#0f6f8f', 30], purple: ['#7847bd', 97],
  green: ['#387068', 29], orange: ['#8f5e15', 130], teal: ['#33635c', 23],
  red: ['#c4314b', 161], grey: ['#6172b0', 61], dim: ['#8990b3', 103],
  faint: ['#c4c8da', 252], fg: ['#3760bf', 25], selbg: ['#c4d0f2', 153],
}

const STATE_COLORS: dict<string> = {
  TODO: 'red', DOING: 'orange', WAIT: 'purple', DONE: 'green', WONT: 'grey', MOVE: 'cyan',
}

def Hi(group: string, color: list<any>, attr = '', bg: list<any> = [])
  var spec = 'guifg=' .. color[0] .. ' ctermfg=' .. color[1]
  if attr != ''
    spec ..= ' gui=' .. attr .. ' cterm=' .. attr
  endif
  if !empty(bg)
    spec ..= ' guibg=' .. bg[0] .. ' ctermbg=' .. bg[1]
  endif
  execute 'highlight default ' .. group .. ' ' .. spec
enddef

def Link(group: string, target: string)
  execute 'highlight default link ' .. group .. ' ' .. target
enddef

export def Highlights()
  var c = &background == 'light' ? LIGHT : DARK
  Hi('PlanitH1', c.blue, 'bold')
  Hi('PlanitH2', c.cyan, 'bold')
  Hi('PlanitH3', c.purple)
  Hi('PlanitH4', c.green)
  Hi('PlanitH5', c.orange)
  Hi('PlanitH6', c.teal)
  for s in config.States()
    Hi('PlanitState' .. s.name, c[get(STATE_COLORS, s.name, s.done ? 'green' : 'red')], 'bold')
  endfor
  Hi('PlanitDoneTitle', c.dim, 'strikethrough')
  Hi('PlanitPrioA', c.red, 'bold')
  Hi('PlanitPrioB', c.orange, 'bold')
  Hi('PlanitPrioC', c.blue, 'bold')
  Hi('PlanitTag', c.purple, 'italic')
  Hi('PlanitStamp', c.orange)
  Hi('PlanitMeta', c.dim)
  Hi('PlanitBox', c.blue, 'bold')
  Hi('PlanitBoxDone', c.green, 'bold')
  Hi('PlanitBullet', c.blue)
  Hi('PlanitLink', c.cyan, 'underline')
  Hi('PlanitCode', c.teal)
  Hi('PlanitProgressDone', c.green)
  Hi('PlanitProgressTrack', c.faint)
  Hi('PlanitProgressCount', c.dim)
  Hi('PlanitOverdue', c.red, 'bold')
  Hi('PlanitDueToday', c.orange, 'bold')
  Hi('PlanitDueLater', c.dim)
  Hi('PlanitDim', c.dim)
  Hi('PlanitFaint', c.faint)
  Hi('PlanitAccent', c.blue, 'bold')
  Hi('PlanitIcon', c.blue)
  Hi('PlanitDanger', c.red, 'bold')
  Hi('PlanitToday', c.orange, 'bold,underline')
  Hi('PlanitMatch', c.orange, 'bold')
  Hi('PlanitPrompt', c.blue, 'bold')
  Hi('PlanitCursor', c.blue)
  Hi('PlanitLogo', c.blue, 'bold')
  Hi('PlanitSection', c.fg, 'bold')
  Hi('PlanitButton', c.blue)
  Link('PlanitTitle', 'Title')
  Link('PlanitFloat', 'Normal')
  Link('PlanitBorder', 'PlanitFaint')
  Hi('PlanitSel', c.fg, 'bold', c.selbg)
  Link('PlanitFile', 'Directory')
enddef

# ------------------------------------------------------------- decorations

const VT_TYPES = {
  planit_vt_bar: 'PlanitProgressDone',
  planit_vt_track: 'PlanitProgressTrack',
  planit_vt_count: 'PlanitProgressCount',
  planit_vt_overdue: 'PlanitOverdue',
  planit_vt_today: 'PlanitDueToday',
  planit_vt_later: 'PlanitDueLater',
}

var timers: dict<number> = {}

def EnsureTypes()
  for [name, hl] in items(VT_TYPES)
    if empty(prop_type_get(name))
      prop_type_add(name, {highlight: hl})
    endif
  endfor
enddef

def Virtual(buf: number, lnum: number, type: string, text: string, pad: number)
  if text != ''
    prop_add(lnum, 0, {type: type, text: text, text_align: 'after',
      text_padding_left: pad, text_wrap: 'truncate', bufnr: buf})
  endif
enddef

export def Enabled(): bool
  return !empty(get(g:, 'planit_decorations', 1)) && has('patch-9.0.1000')
enddef

# Text shown after a heading: a progress bar for children/checklists and the
# relative due date for open tasks.
export def Decorate(buf: number)
  if !bufloaded(buf) || getbufvar(buf, '&filetype') != 'planit'
    return
  endif
  EnsureTypes()
  for name in keys(VT_TYPES)
    prop_remove({type: name, bufnr: buf, all: true})
  endfor
  if !Enabled()
    return
  endif
  var today = date.Today()
  var bar = config.Icon('bar')
  var win = bufwinid(buf)
  var width = win > 0 ? winwidth(win) : &columns
  var lines = getbufline(buf, 1, '$')
  for h in parse.ParseLines(lines)
    # [type, text, gap before, priority]; lowest priority goes first when the
    # line is too long, so nothing ever wraps onto a second row
    var parts: list<list<any>> = []
    var total = h.total_children + h.total_boxes
    if total > 0
      var done = h.done_children + h.done_boxes
      var filled = done * 10 / total
      add(parts, ['planit_vt_bar', repeat(bar, filled), 2, 1])
      add(parts, ['planit_vt_track', repeat(bar, 10 - filled), filled > 0 ? 0 : 2, 1])
      add(parts, ['planit_vt_count', printf(' %d/%d', done, total), 0, 2])
    endif
    if h.state != '' && !config.IsDone(h.state)
      var deadline = parse.StampDays(h.deadline)
      var scheduled = parse.StampDays(h.scheduled)
      if date.Valid(deadline)
        var [kind, text] = DueText(deadline, today, true)
        add(parts, [kind, text, 3, 4])
      endif
      if date.Valid(scheduled)
        var [kind, text] = DueText(scheduled, today, false)
        add(parts, [kind, text, 3, 3])
      endif
    endif
    var avail = width - strdisplaywidth(lines[h.lnum - 1]) - 2
    for prio in [1, 2, 3, 4]
      if Width(parts) <= avail
        break
      endif
      filter(parts, (_, p) => p[3] != prio)
    endfor
    var first = true
    for [type, text, gap, _] in parts
      Virtual(buf, h.lnum, type, text, first ? 2 : gap)
      first = false
    endfor
  endfor
enddef

def Width(parts: list<list<any>>): number
  var w = 0
  var first = true
  for p in parts
    w += strdisplaywidth(p[1]) + (first ? 2 : p[2])
    first = false
  endfor
  return w
enddef

export def DueText(days: number, today: number, deadline: bool): list<string>
  var icon = config.Icon(deadline ? 'deadline' : 'scheduled')
  var rel = date.Relative(days)
  if days < today
    return ['planit_vt_overdue', icon .. ' ' .. (deadline ? 'overdue ' : 'since ') .. (today - days) .. 'd']
  elseif days == today
    return ['planit_vt_today', icon .. ' ' .. (deadline ? 'due today' : 'today')]
  endif
  return ['planit_vt_later', icon .. ' ' .. (deadline ? 'due ' : '') .. rel]
enddef

# Debounced Decorate() for use from TextChanged and friends.
export def Schedule(buf: number)
  if has_key(timers, buf)
    timer_stop(timers[buf])
  endif
  timers[buf] = timer_start(80, (_) => {
    remove(timers, buf)
    Decorate(buf)
  })
enddef
