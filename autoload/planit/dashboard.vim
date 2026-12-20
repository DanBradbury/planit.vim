vim9script
# planit.vim - the dashboard: agenda, every open task, and quick actions

import './actions.vim'
import './config.vim'
import './date.vim'
import './menu.vim'
import './parse.vim'
import './render.vim'
import './store.vim'
import './ui.vim'
import './util.vim'

const BUFNAME = 'planit://dashboard'

var collapsed: dict<bool> = {'section:done': true}
var tag_filter = ''
var out: list<dict<any>> = []
var rows: list<dict<any>> = []
var rendered_once = false

def I(name: string): string
  return config.Icon(name)
enddef

export def Open()
  render.Highlights()
  var b = store.FindBuf(BUFNAME)
  if b > 0
    var win = bufwinid(b)
    if win > 0
      win_gotoid(win)
    else
      execute 'silent keepalt buffer ' .. b
    endif
  else
    execute 'silent keepalt ' .. (&modified && !&hidden ? 'new' : 'enew')
    execute 'silent file ' .. BUFNAME
    Setup()
  endif
  Clean()
  Render()
enddef

def Setup()
  setlocal buftype=nofile bufhidden=hide noswapfile nobuflisted nomodifiable
  setlocal nonumber norelativenumber nolist nowrap nospell nofoldenable
  setlocal signcolumn=no foldcolumn=0 colorcolumn= cursorline conceallevel=0
  setlocal nocursorcolumn nocursorbind noscrollbind nospell nolinebreak
  # Keep other plugins out: they hook FileType and mark this scratch view up
  # (trailing-whitespace matches, git signs, indent guides, linters...).
  b:gitgutter_enabled = 0
  b:signify_disable = 1
  b:indentLine_enabled = 0
  b:indent_blankline_enabled = false
  b:miniindentscope_disable = true
  b:ale_enabled = 0
  b:coc_enabled = 0
  b:coc_diagnostic_disable = 1
  b:copilot_enabled = false
  b:editorconfig = false
  b:airline_whitespace_disabled = 1
  b:strip_whitespace_on_save = 0
  noautocmd setlocal filetype=planitdash
  nnoremap <buffer> <silent> <CR> <ScriptCmd>OnEnter()<CR>
  nnoremap <buffer> <silent> <2-LeftMouse> <ScriptCmd>OnEnter()<CR>
  nnoremap <buffer> <silent> q <ScriptCmd>Close()<CR>
  nnoremap <buffer> <silent> r <ScriptCmd>Render()<CR>
  augroup planit_dashboard
    autocmd!
    autocmd BufEnter planit://dashboard Render()
    autocmd BufWinEnter,WinEnter,BufEnter,CursorMoved,ModeChanged,WinResized planit://dashboard Clean()
    autocmd VimResized * OnResize()
  augroup END
enddef

# Strip window decorations other plugins add (matches, signs, guides).
def Clean()
  if &filetype != 'planitdash'
    return
  endif
  clearmatches()
  setlocal signcolumn=no foldcolumn=0 colorcolumn= nolist nonumber norelativenumber
  setlocal nocursorcolumn conceallevel=0 syntax=off
  syntax clear
  if !empty(sign_getplaced(bufnr())[0].signs)
    sign_unplace('*', {buffer: bufnr()})
  endif
enddef

def OnResize()
  if bufwinid(BUFNAME) > 0
    Render()
  endif
enddef

def Close()
  if len(getbufinfo({buflisted: 1})) > 0 && bufnr('#') > 0 && buflisted(bufnr('#'))
    execute 'buffer #'
  elseif winnr('$') > 1
    close
  else
    enew
  endif
enddef

# ------------------------------------------------------------------ build

def Push(line: dict<any>, row: dict<any> = {})
  add(out, line)
  add(rows, row)
enddef

def Blank()
  Push({text: '', props: []})
enddef

def PrioRank(p: string): number
  return p == '' ? 9 : char2nr(p)
enddef

def When(t: dict<any>): number
  var d = parse.StampDays(t.deadline)
  var s = parse.StampDays(t.scheduled)
  if date.Valid(d) && date.Valid(s)
    return min([d, s])
  endif
  return date.Valid(d) ? d : s
enddef

def ByDate(a: dict<any>, b: dict<any>): number
  var wa = When(a)
  var wb = When(b)
  if wa != wb
    return wa < wb ? -1 : 1
  endif
  return PrioRank(a.priority) - PrioRank(b.priority)
enddef

export def Render()
  var b = store.FindBuf(BUFNAME)
  if b < 0
    return
  endif
  var win = bufwinid(b)
  if win > 0 && win == win_getid()
    Clean()
  endif
  var W = min([(win > 0 ? winwidth(win) : &columns) - 4, 110])
  out = []
  rows = []

  var today = date.Today()
  var tasks = store.Tasks()
  if tag_filter != ''
    filter(tasks, (_, t) => index(t.tags, tag_filter) >= 0)
  endif
  var overdue: list<dict<any>> = []
  var due_today: list<dict<any>> = []
  var upcoming: list<dict<any>> = []
  var open: list<dict<any>> = []
  var done_recent: list<dict<any>> = []
  for t in tasks
    if config.IsDone(t.state)
      var closed = parse.StampDays(t.closed)
      if date.Valid(closed) && closed > today - 7
        add(done_recent, t)
      endif
      continue
    endif
    add(open, t)
    var d = parse.StampDays(t.deadline)
    var s = parse.StampDays(t.scheduled)
    if (date.Valid(d) && d < today) || (date.Valid(s) && s < today)
      add(overdue, t)
    elseif d == today || s == today
      add(due_today, t)
    else
      var w = When(t)
      if date.Valid(w) && w <= today + 7
        add(upcoming, t)
      endif
    endif
  endfor
  sort(overdue, ByDate)
  sort(upcoming, ByDate)
  sort(due_today, (a, c) => PrioRank(a.priority) - PrioRank(c.priority))
  sort(done_recent, (a, c) => a.closed > c.closed ? -1 : a.closed < c.closed ? 1 : 0)

  # header
  Blank()
  var title = I('logo') .. ' planit'
  var day = date.Long(today)
  Push(util.Seg([['  ', ''], [title, 'PlanitLogo'],
    [repeat(' ', max([2, W - strdisplaywidth(title) - strdisplaywidth(day)])), ''], [day, 'PlanitDim']]))
  Push(util.Seg([['  ' .. repeat(I('sep'), W), 'PlanitFaint']]))
  var stats: list<list<string>> = [['  ', '']]
  for [n, label, hl] in [[len(open), 'open', 'PlanitSection'], [len(due_today), 'today', 'PlanitDueToday'],
      [len(overdue), 'overdue', 'PlanitOverdue'], [len(done_recent), 'done this week', 'PlanitStateDONE']]
    if len(stats) > 1
      add(stats, ['   ', ''])
    endif
    add(stats, [string(n), n > 0 ? hl : 'PlanitDim'])
    add(stats, [' ' .. label, 'PlanitDim'])
  endfor
  if tag_filter != ''
    add(stats, ['     ' .. I('filter') .. ' #' .. tag_filter .. ' ', 'PlanitTag'])
    add(stats, ['(clear)', 'PlanitDim'])
  endif
  Push(util.Seg(stats), tag_filter != '' ? {kind: 'clear_filter'} : {})
  Blank()
  Buttons()
  Blank()

  if empty(tasks) && tag_filter == ''
    Welcome(W)
    Finish(b)
    return
  endif

  if !empty(overdue)
    Section('overdue', I('overdue'), 'Overdue', 'PlanitOverdue', overdue, W)
  endif
  Section('today', I('today'), 'Today', 'PlanitDueToday', due_today, W, 'Nothing scheduled for today')
  if !empty(upcoming)
    Section('upcoming', I('upcoming'), 'Next 7 days', 'PlanitAccent', upcoming, W)
  endif
  OpenByFile(open, W)
  if !empty(done_recent)
    Section('done', I('done'), 'Done this week', 'PlanitStateDONE', done_recent, W)
  endif
  Finish(b)
enddef

def Finish(b: number)
  var win = bufwinid(b)
  var cur = win > 0 ? line('.', win) : 1
  setbufvar(b, '&modifiable', true)
  silent deletebufline(b, 1, '$')
  setbufline(b, 1, mapnew(out, (_, l) => l.text))
  for i in range(len(out))
    util.ApplyProps(b, i + 1, out[i].props)
  endfor
  setbufvar(b, '&modifiable', false)
  setbufvar(b, '&modified', false)
  if win > 0
    var target = cur
    if !rendered_once || cur > len(out)
      target = FirstTaskRow()
      rendered_once = true
    endif
    win_execute(win, 'cursor(' .. target .. ', 1)')
  endif
enddef

def FirstTaskRow(): number
  for i in range(len(rows))
    if get(rows[i], 'kind', '') == 'task'
      return i + 1
    endif
  endfor
  return 1
enddef

const BUTTONS = [
  ['add', 'New task', 'new'],
  ['search', 'Search', 'search'],
  ['filter', 'Filter', 'filter'],
  ['today', 'Today', 'today'],
  ['note', 'Files', 'files'],
  ['refresh', 'Refresh', 'refresh'],
]

def Buttons()
  var parts: list<list<string>> = [['  ', '']]
  var ranges: list<dict<any>> = []
  var col = 2
  for [icon, label, action] in BUTTONS
    var text = ' ' .. I(icon) .. ' ' .. label .. ' '
    add(ranges, {start: col, end: col + len(text), action: action})
    add(parts, [text, 'PlanitButton'])
    add(parts, ['  ', ''])
    col += len(text) + 2
  endfor
  Push(util.Seg(parts), {kind: 'buttons', ranges: ranges})
enddef

def Welcome(W: number)
  var lines = [
    ['Nothing planned yet.', 'PlanitSection'],
    ['', ''],
    ['Put the cursor on a button above and press Enter, or:', 'PlanitDim'],
    ['', ''],
  ]
  for [t, hl] in lines
    Push(util.Seg([['    ' .. t, hl]]))
  endfor
  Push(util.Seg([['    ' .. I('add') .. ' ', 'PlanitAccent'], ['Capture your first task', 'PlanitButton']]), {kind: 'action', action: 'new'})
  Push(util.Seg([['    ' .. I('today') .. ' ', 'PlanitAccent'], ['Start today’s note', 'PlanitButton']]), {kind: 'action', action: 'today'})
  Push(util.Seg([['    ' .. I('note') .. ' ', 'PlanitAccent'], ['Open or create a plan file', 'PlanitButton']]), {kind: 'action', action: 'files'})
  Blank()
  Push(util.Seg([['    Plans live in ' .. fnamemodify(config.Home(), ':~') .. ' (g:planit_home); any *.plan you save is remembered.', 'PlanitFaint']]))
enddef

def SectionHeader(key: string, icon: string, label: string, hl: string, count: number)
  var closed = get(collapsed, 'section:' .. key, false)
  Push(util.Seg([['  ' .. (closed ? I('closed_group') : I('open_group')) .. ' ', 'PlanitDim'],
    [icon .. ' ', hl], [label, 'PlanitSection'], ['  ' .. count, 'PlanitDim']]),
    {kind: 'toggle', key: 'section:' .. key})
enddef

def Section(key: string, icon: string, label: string, hl: string, tasks: list<dict<any>>, W: number, empty_msg = '')
  SectionHeader(key, icon, label, hl, len(tasks))
  if !get(collapsed, 'section:' .. key, false)
    if empty(tasks) && empty_msg != ''
      Push(util.Seg([['      ' .. empty_msg, 'PlanitFaint']]))
    endif
    for t in tasks
      TaskRow(t, W, 6, true)
    endfor
  endif
  Blank()
enddef

def OpenByFile(open: list<dict<any>>, W: number)
  SectionHeader('open', I('open'), 'All open tasks', 'PlanitAccent', len(open))
  if !get(collapsed, 'section:open', false)
    var files: list<string> = []
    var by: dict<list<dict<any>>> = {}
    for t in open
      if !has_key(by, t.file)
        by[t.file] = []
        add(files, t.file)
      endif
      add(by[t.file], t)
    endfor
    if empty(files)
      Push(util.Seg([['      All clear ' .. I('done'), 'PlanitFaint']]))
    endif
    for f in files
      var key = 'file:' .. f
      var closed = get(collapsed, key, false)
      Push(util.Seg([['    ' .. (closed ? I('closed_group') : I('open_group')) .. ' ', 'PlanitDim'],
        [store.Display(f), 'PlanitFile'], ['  ' .. len(by[f]), 'PlanitDim']]),
        {kind: 'toggle', key: key, file: f})
      if !closed
        for t in by[f]
          TaskRow(t, W, 6, false)
        endfor
      endif
    endfor
  endif
  Blank()
enddef

def TaskRow(t: dict<any>, W: number, indent: number, show_file: bool)
  var crumb = show_file ? store.Display(t.file) : ''
  if !empty(t.path)
    crumb ..= (crumb == '' ? '' : ' ' .. I('crumb') .. ' ') .. t.path[-1]
  endif
  crumb = util.Trunc(crumb, 30)

  var when = ''
  var when_hl = 'PlanitDueLater'
  var today = date.Today()
  if config.IsDone(t.state)
    var c = parse.StampDays(t.closed)
    when = date.Valid(c) ? date.Relative(c) : ''
    when_hl = 'PlanitDim'
  else
    var d = parse.StampDays(t.deadline)
    var s = parse.StampDays(t.scheduled)
    var target = date.Valid(d) ? d : s
    if date.Valid(target)
      var [kind, text] = render.DueText(target, today, date.Valid(d))
      when = text
      when_hl = kind == 'planit_vt_overdue' ? 'PlanitOverdue'
        : kind == 'planit_vt_today' ? 'PlanitDueToday' : 'PlanitDueLater'
    endif
  endif

  var right = util.PadLeft(when, 16)
  var rightw = strdisplaywidth(crumb) + 2 + strdisplaywidth(right)
  var icon = config.StateIcon(t.state)
  var state = util.Pad(t.state, 5)
  var prio = t.priority == '' ? '' : t.priority .. ' '
  var tags = empty(t.tags) ? '' : '  #' .. join(t.tags, ' #')
  var leftw = indent + strdisplaywidth(icon) + 1 + 5 + 1 + strdisplaywidth(prio)
  var room = W + 2 - leftw - rightw - 2
  var title = util.Trunc(t.title, room)
  if strdisplaywidth(title .. tags) > room
    tags = ''
  endif
  var gap = max([2, W + 2 - leftw - strdisplaywidth(title .. tags) - rightw])
  var done = config.IsDone(t.state)

  Push(util.Seg([
    [repeat(' ', indent), ''],
    [icon .. ' ', config.StateGroup(t.state)],
    [state .. ' ', config.StateGroup(t.state)],
    [prio, 'PlanitPrio' .. t.priority],
    [title, done ? 'PlanitDoneTitle' : ''],
    [tags, 'PlanitTag'],
    [repeat(' ', gap), ''],
    [crumb, 'PlanitDim'],
    ['  ', ''],
    [right, when_hl],
  ]), {kind: 'task', task: t})
enddef

# ------------------------------------------------------------------ enter

def OnEnter()
  var row = get(rows, line('.') - 1, {})
  var kind = get(row, 'kind', '')
  if kind == 'task'
    TaskMenu(row.task)
  elseif kind == 'toggle'
    collapsed[row.key] = !get(collapsed, row.key, false)
    Render()
  elseif kind == 'buttons'
    var c = col('.') - 1
    for r in row.ranges
      if c >= r.start && c < r.end
        Action(r.action)
        return
      endif
    endfor
    ActionsMenu()
  elseif kind == 'action'
    Action(row.action)
  elseif kind == 'clear_filter'
    tag_filter = ''
    Render()
  else
    ActionsMenu()
  endif
enddef

def ActionsMenu()
  var items: list<dict<any>> = []
  for [icon, label, action] in BUTTONS
    add(items, {icon: I(icon), text: label, action: action})
  endfor
  ui.Menu('planit', items, (it) => Action(it.action))
enddef

def Action(name: string)
  if name == 'new'
    NewTask()
  elseif name == 'search'
    menu.SearchTasks()
  elseif name == 'filter'
    FilterMenu()
  elseif name == 'today'
    menu.OpenToday()
  elseif name == 'files'
    menu.OpenFile()
  else
    Render()
  endif
enddef

def FilterMenu()
  var items: list<dict<any>> = []
  if tag_filter != ''
    add(items, {icon: '✕', text: 'Show everything', tag: ''})
  endif
  for t in store.AllTags()
    add(items, {icon: '#', icon_hl: 'PlanitTag', text: t, tag: t, hint: t == tag_filter ? 'active' : ''})
  endfor
  if empty(items)
    util.Notify('no tags yet, add some with Enter > Tags… on a task')
    return
  endif
  ui.Pick(items, {title: 'Filter by tag', placeholder: 'Search tags'}, (it) => {
    tag_filter = it.tag
    Render()
  })
enddef

def TaskMenu(t: dict<any>)
  var buf = store.EnsureBuf(t.file)
  var lnum = store.Locate(buf, t)
  if lnum == 0
    util.Notify('that task moved, refreshing', 'PlanitDanger')
    Render()
    return
  endif
  var ctx = {buf: buf, local: false, OnChange: () => Render()}
  var extra = [
    {icon: I('link'), icon_hl: 'PlanitAccent', text: 'Open', hint: store.Display(t.file),
      run: () => menu.JumpTo(t.file, lnum)},
  ]
  menu.HeadingMenu(ctx, lnum, extra)
enddef

def NewTask()
  ui.Input('New task', '', (title) => {
    if trim(title) == ''
      return
    endif
    var targets: list<dict<any>> = [{icon: '▣', icon_hl: 'PlanitAccent', text: 'Inbox',
      hint: fnamemodify(store.InboxFile(), ':t'), inbox: true}]
    for h in store.AllHeadings()
      if h.state == ''
        add(targets, {icon: I('h' .. min([h.level, 6])), icon_hl: 'PlanitH' .. min([h.level, 6]),
          text: join(h.path + [h.title], ' ' .. I('crumb') .. ' '), hint: store.Display(h.file),
          file: h.file, lnum: h.lnum, title: h.title, level: h.level})
      endif
    endfor
    ui.Pick(targets, {title: 'Add “' .. util.Trunc(trim(title), 30) .. '” to', placeholder: 'Search headings'}, (it) => {
      if get(it, 'inbox', false)
        menu.Capture(title)
        AskDate(store.InboxFile(), trim(title))
        return
      endif
      var buf = store.EnsureBuf(it.file)
      var lnum = store.Locate(buf, it)
      if lnum == 0
        return
      endif
      actions.AddHeading(buf, lnum, 'child', trim(title), config.TodoState())
      actions.Save(buf)
      AskDate(it.file, trim(title))
    })
  }, 'What needs doing?')
enddef

# offer to schedule the task that was just added
def AskDate(file: string, title: string)
  Render()
  menu.PickDate('When?', date.NONE, (d) => {
    var buf = store.EnsureBuf(file)
    var lnum = 0
    for h in parse.ParseLines(getbufline(buf, 1, '$'))
      if h.title ==# title
        lnum = h.lnum
      endif
    endfor
    if lnum > 0 && date.Valid(d)
      actions.SetDate(buf, lnum, 'scheduled', d)
      actions.Save(buf)
    endif
    Render()
  })
enddef
