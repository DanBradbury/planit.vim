vim9script
# planit.vim - the <Enter> menu and the flows behind each entry

import './actions.vim'
import './config.vim'
import './date.vim'
import './parse.vim'
import './render.vim'
import './store.vim'
import './ui.vim'
import './util.vim'

def Run(it: dict<any>)
  if has_key(it, 'run')
    var F: func = it.run
    F()
  endif
enddef

def Sep(label = ''): dict<any>
  return {sep: true, text: label}
enddef

def I(name: string): string
  return config.Icon(name)
enddef

# ctx: {buf, local (cursor lives in this buffer), OnChange (optional)}
def Changed(ctx: dict<any>)
  actions.Save(ctx.buf)
  render.Schedule(ctx.buf)
  if has_key(ctx, 'OnChange')
    var F: func = ctx.OnChange
    F()
  endif
enddef

def GoTo(ctx: dict<any>, lnum: number)
  if ctx.local && lnum > 0
    cursor(lnum, 1)
    normal! zv
  endif
enddef

def LocalCtx(): dict<any>
  return {buf: bufnr(), local: true}
enddef

# ------------------------------------------------------------------ entry

export def OnEnter()
  var lnum = line('.')
  var text = getline(lnum)
  var link = LinkUnderCursor()
  if link != ''
    OpenLink(link)
  elseif parse.IsHeadline(text)
    HeadingMenu(LocalCtx(), lnum)
  elseif parse.IsPlanning(text) && lnum > 1 && parse.IsHeadline(getline(lnum - 1))
    HeadingMenu(LocalCtx(), lnum - 1)
  elseif !empty(parse.ParseCheckbox(text))
    CheckboxMenu(LocalCtx(), lnum)
  else
    GeneralMenu(LocalCtx(), lnum)
  endif
enddef

# --------------------------------------------------------------- headings

export def HeadingMenu(ctx: dict<any>, lnum: number, extra: list<dict<any>> = [])
  var buf = ctx.buf
  var h = parse.ParseHeadline(getbufline(buf, lnum)[0])
  if empty(h)
    return
  endif
  var heads = parse.ParseLines(getbufline(buf, 1, '$'))
  var info = get(filter(copy(heads), (_, v) => v.lnum == lnum), 0, {})
  var items: list<dict<any>> = copy(extra)

  if h.state == ''
    add(items, {icon: config.StateIcon(config.TodoState()), icon_hl: config.StateGroup(config.TodoState()),
      text: 'Make it a task', run: () => {
        actions.SetState(buf, lnum, config.TodoState())
        Changed(ctx)
      }})
  elseif config.IsDone(h.state)
    add(items, {icon: '↺', text: 'Reopen', run: () => {
      actions.SetState(buf, lnum, config.TodoState())
      Changed(ctx)
    }})
  else
    add(items, {icon: config.StateIcon(config.DoneState()), icon_hl: config.StateGroup(config.DoneState()),
      text: 'Mark done', run: () => {
        actions.SetState(buf, lnum, config.DoneState())
        Changed(ctx)
      }})
  endif
  add(items, {icon: '◐', text: 'Set state…', hint: h.state == '' ? 'none' : h.state,
    run: () => PickState(h.state, (s) => {
      actions.SetState(buf, lnum, s)
      Changed(ctx)
    })})
  add(items, {icon: '!', text: 'Priority…', hint: h.priority == '' ? 'none' : h.priority,
    run: () => PickPriority(h.priority, (pr) => {
      actions.SetPriority(buf, lnum, pr)
      Changed(ctx)
    })})
  var sched = parse.StampDays(get(info, 'scheduled', ''))
  var dead = parse.StampDays(get(info, 'deadline', ''))
  add(items, {icon: I('scheduled'), text: 'Schedule…',
    hint: date.Valid(sched) ? date.Relative(sched) : 'none',
    run: () => PickDate('Schedule', sched, (d) => {
      actions.SetDate(buf, lnum, 'scheduled', d)
      Changed(ctx)
    })})
  add(items, {icon: I('deadline'), text: 'Deadline…',
    hint: date.Valid(dead) ? date.Relative(dead) : 'none',
    run: () => PickDate('Deadline', dead, (d) => {
      actions.SetDate(buf, lnum, 'deadline', d)
      Changed(ctx)
    })})
  add(items, {icon: '#', text: 'Tags…', hint: empty(h.tags) ? 'none' : join(h.tags, ' '),
    run: () => EditTags(ctx, lnum)})
  add(items, {icon: I('note'), text: 'Rename…', run: () => ui.Input('Rename', h.title, (t) => {
    if trim(t) != ''
      actions.SetTitle(buf, lnum, trim(t))
      Changed(ctx)
    endif
  })})

  add(items, Sep('add'))
  add(items, {icon: I('add'), text: 'Task below', run: () => AddHeadingFlow(ctx, lnum, 'sibling', true)})
  add(items, {icon: '↳', text: 'Subtask', run: () => AddHeadingFlow(ctx, lnum, 'child', true)})
  add(items, {icon: I('box'), text: 'Checklist item', run: () => AddCheckboxFlow(ctx, lnum)})
  add(items, {icon: I('h2'), text: 'Heading below', run: () => AddHeadingFlow(ctx, lnum, 'sibling', false)})

  add(items, Sep('organize'))
  if ctx.local && foldlevel(lnum) > 0 && lnum < actions.SubtreeEnd(buf, lnum)
    add(items, {icon: foldclosed(lnum) > 0 ? I('closed_group') : I('open_group'),
      text: foldclosed(lnum) > 0 ? 'Expand' : 'Collapse', run: () => {
        cursor(lnum, 1)
        normal! za
      }})
  endif
  add(items, {icon: '⇅', text: 'Move…', run: () => MoveMenu(ctx, lnum)})
  add(items, {icon: '✗', icon_hl: 'PlanitDanger', text: 'Delete…', run: () => {
    var n = actions.SubtreeEnd(buf, lnum) - lnum
    ui.Confirm('Delete “' .. util.Trunc(h.title, 30) .. '”' .. (n > 0 ? ' and ' .. n .. ' lines' : '') .. '?', () => {
      actions.DeleteSubtree(buf, lnum)
      Changed(ctx)
    }, 'Delete')
  }})
  if ctx.local
    AppendGlobal(items)
  endif
  ui.Menu(util.Trunc(h.title == '' ? 'Heading' : h.title, 40), items, Run, {at_cursor: ctx.local})
enddef

def MoveMenu(ctx: dict<any>, lnum: number)
  var buf = ctx.buf
  ui.Menu('Move', [
    {icon: '↑', text: 'Up', run: () => {
      var l = actions.Move(buf, lnum, -1)
      Changed(ctx)
      GoTo(ctx, l)
    }},
    {icon: '↓', text: 'Down', run: () => {
      var l = actions.Move(buf, lnum, 1)
      Changed(ctx)
      GoTo(ctx, l)
    }},
    {icon: '←', text: 'Promote (outdent)', run: () => {
      actions.Shift(buf, lnum, -1)
      Changed(ctx)
    }},
    {icon: '→', text: 'Demote (indent)', run: () => {
      actions.Shift(buf, lnum, 1)
      Changed(ctx)
    }},
    {icon: I('link'), text: 'Refile under…', run: () => RefileFlow(ctx, lnum)},
  ], Run, {at_cursor: ctx.local})
enddef

def AddHeadingFlow(ctx: dict<any>, lnum: number, how: string, task: bool)
  ui.Input(task ? 'New task' : 'New heading', '', (title) => {
    if trim(title) == ''
      return
    endif
    var l = actions.AddHeading(ctx.buf, lnum, how, trim(title), task ? config.TodoState() : '')
    Changed(ctx)
    GoTo(ctx, l)
  }, 'What needs doing?')
enddef

def AddCheckboxFlow(ctx: dict<any>, lnum: number)
  ui.Input('New checklist item', '', (text) => {
    if trim(text) == ''
      return
    endif
    var l = actions.AddCheckbox(ctx.buf, lnum, trim(text))
    Changed(ctx)
    GoTo(ctx, l)
  })
enddef

def RefileFlow(ctx: dict<any>, lnum: number)
  var src = getbufline(ctx.buf, lnum)[0]
  var file = fnamemodify(bufname(ctx.buf), ':p')
  var items = HeadingItems(store.AllHeadings(), true)
  ui.Pick(items, {title: 'Refile under', placeholder: 'Search headings'}, (it) => {
    var dbuf = store.EnsureBuf(it.file)
    var dl = store.Locate(dbuf, it)
    if dl == 0 || !actions.Refile(ctx.buf, lnum, dbuf, dl)
      util.Notify('cannot refile there', 'PlanitDanger')
      return
    endif
    Changed(ctx)
    if dbuf != ctx.buf
      actions.Save(dbuf)
    endif
    util.Notify('moved to ' .. it.title)
  })
enddef

def EditTags(ctx: dict<any>, lnum: number)
  var h = parse.ParseHeadline(getbufline(ctx.buf, lnum)[0])
  var known = store.AllTags()
  for t in h.tags
    if index(known, t) < 0
      add(known, t)
    endif
  endfor
  var items: list<dict<any>> = [{icon: I('done'), icon_hl: 'PlanitAccent', text: 'Done', done: true}]
  for t in sort(known)
    var on = index(h.tags, t) >= 0
    add(items, {icon: on ? I('box_done') : I('box'), icon_hl: on ? 'PlanitBoxDone' : 'PlanitDim',
      text: t, tag: t})
  endfor
  ui.Pick(items, {title: 'Tags', placeholder: 'Type to find or create a tag', create: true}, (it) => {
    if get(it, 'done', false)
      return
    endif
    var tag = get(it, 'create', false) ? substitute(trim(it.query), '[[:space:]:]\+', '_', 'g') : it.tag
    var tags = copy(h.tags)
    var idx = index(tags, tag)
    if idx >= 0
      remove(tags, idx)
    else
      add(tags, tag)
    endif
    actions.SetTags(ctx.buf, lnum, tags)
    Changed(ctx)
    EditTags(ctx, lnum)
  })
enddef

# -------------------------------------------------------------- checklist

def CheckboxMenu(ctx: dict<any>, lnum: number)
  var buf = ctx.buf
  var cb = parse.ParseCheckbox(getline(lnum))
  var open = cb.mark == ' '
  var items: list<dict<any>> = [
    {icon: open ? I('box_done') : I('box'), icon_hl: open ? 'PlanitBoxDone' : 'PlanitBox',
      text: open ? 'Check' : 'Uncheck', run: () => {
        actions.SetCheckbox(buf, lnum, open ? 'x' : ' ')
        Changed(ctx)
      }},
    {icon: I('add'), text: 'Add item below', run: () => AddCheckboxFlow(ctx, lnum)},
    {icon: I('box_wont'), text: 'Won’t do', run: () => {
      actions.SetCheckbox(buf, lnum, '-')
      Changed(ctx)
    }},
    {icon: config.StateIcon(config.TodoState()), text: 'Turn into a task', run: () => {
      var l = actions.CheckboxToTask(buf, lnum)
      Changed(ctx)
      GoTo(ctx, l)
    }},
    {icon: '✗', icon_hl: 'PlanitDanger', text: 'Delete item', run: () => {
      actions.DeleteLine(buf, lnum)
      Changed(ctx)
    }},
  ]
  var head = actions.HeadAt(buf, lnum)
  if head > 0
    add(items, Sep())
    add(items, {icon: I('h1'), text: util.Trunc(parse.ParseHeadline(getline(head)).title, 30),
      hint: 'heading ' .. I('crumb'), run: () => HeadingMenu(ctx, head)})
  endif
  AppendGlobal(items)
  ui.Menu(util.Trunc(cb.text == '' ? 'Checklist item' : cb.text, 40), items, Run)
enddef

# ---------------------------------------------------------------- general

def GeneralMenu(ctx: dict<any>, lnum: number)
  var buf = ctx.buf
  var head = actions.HeadAt(buf, lnum)
  var items: list<dict<any>> = []
  if head > 0
    var title = util.Trunc(parse.ParseHeadline(getline(head)).title, 28)
    add(items, {icon: I('add'), text: 'Add task to “' .. title .. '”',
      run: () => AddHeadingFlow(ctx, head, 'child', true)})
    add(items, {icon: I('box'), text: 'Add checklist item', run: () => {
      ui.Input('New checklist item', '', (t) => {
        if trim(t) != ''
          var indent = repeat(' ', parse.HeadlineLevel(getline(head)) + 1)
          appendbufline(buf, lnum, indent .. '- [ ] ' .. trim(t))
          Changed(ctx)
          GoTo(ctx, lnum + 1)
        endif
      })
    }})
    add(items, {icon: I('h1'), text: title, hint: 'heading ' .. I('crumb'), run: () => HeadingMenu(ctx, head)})
    add(items, Sep())
  endif
  add(items, {icon: I('h1'), text: 'New heading', run: () => AddHeadingFlow(ctx, 0, 'top', false)})
  add(items, {icon: config.StateIcon(config.TodoState()), text: 'New task', run: () => {
    if head > 0
      AddHeadingFlow(ctx, head, 'child', true)
    else
      AddHeadingFlow(ctx, 0, 'top', true)
    endif
  }})
  add(items, {icon: I('scheduled'), text: 'Insert date…', run: () => {
    ui.Calendar('Insert date', date.Today(), (d) => {
      var stamp = '<' .. date.Format(d) .. '>'
      var col = col('.')
      var t = getline(lnum)
      setline(lnum, strpart(t, 0, col) .. (t == '' ? '' : ' ') .. stamp .. strpart(t, col))
    })
  }})
  AppendGlobal(items)
  ui.Menu('planit', items, Run)
enddef

# entries available from every in-buffer menu
def AppendGlobal(items: list<dict<any>>)
  add(items, Sep('go'))
  add(items, {icon: I('search'), text: 'Jump to heading…', run: () => JumpToHeading(false)})
  add(items, {icon: I('search'), text: 'Search all tasks…', run: () => SearchTasks()})
  add(items, {icon: I('logo'), icon_hl: 'PlanitLogo', text: 'Dashboard', run: () => execute('Planit')})
  add(items, {icon: I('today'), text: 'Today’s note', run: () => OpenToday()})
enddef

# ---------------------------------------------------------------- prompts

export def PickState(current: string, Callback: func)
  var items: list<dict<any>> = []
  var sel = 0
  for s in config.States()
    if s.name == config.Canonical(current)
      sel = len(items)
    endif
    add(items, {icon: config.StateIcon(s.name), icon_hl: config.StateGroup(s.name),
      text: s.name, hint: s.done ? 'closed' : 'open', state: s.name})
  endfor
  add(items, {icon: ' ', text: 'No state', hint: 'plain heading', state: ''})
  ui.Menu('State', items, (it) => Callback(it.state), {select: sel})
enddef

export def PickPriority(current: string, Callback: func)
  var items = [
    {icon: '▲', icon_hl: 'PlanitPrioA', text: 'A', hint: 'high', value: 'A'},
    {icon: '■', icon_hl: 'PlanitPrioB', text: 'B', hint: 'medium', value: 'B'},
    {icon: '▼', icon_hl: 'PlanitPrioC', text: 'C', hint: 'low', value: 'C'},
    {icon: ' ', text: 'None', value: ''},
  ]
  var sel = max([0, index(['A', 'B', 'C', ''], current)])
  ui.Menu('Priority', items, (it) => Callback(it.value), {select: sel})
enddef

# Callback receives a day number, or date.NONE to clear the date.
export def PickDate(title: string, current: number, Callback: func)
  var today = date.Today()
  var sat = date.Weekday(today) == 6 ? today : date.NextWeekday(today, 6)
  var mon = date.NextWeekday(today, 1)
  var items: list<dict<any>> = [
    {icon: I('today'), icon_hl: 'PlanitDueToday', text: 'Today', hint: date.Short(today), days: today},
    {icon: '→', text: 'Tomorrow', hint: date.Short(today + 1), days: today + 1},
    {icon: '☾', text: 'This weekend', hint: date.Short(sat), days: sat},
    {icon: '»', text: 'Next week', hint: date.Short(mon), days: mon},
    {icon: '»', text: 'In two weeks', hint: date.Short(today + 14), days: today + 14},
    {icon: '»', text: 'Next month', hint: date.Short(date.AddMonths(today, 1)), days: date.AddMonths(today, 1)},
    Sep(),
    {icon: '▦', text: 'Calendar…', calendar: true},
    {icon: I('note'), text: 'Type a date…', hint: 'fri, +3d, dec 25', typed: true},
  ]
  if date.Valid(current)
    add(items, {icon: '✕', icon_hl: 'PlanitDanger', text: 'Remove date', hint: date.Short(current), days: date.NONE})
  endif
  ui.Menu(title, items, (it) => {
    if get(it, 'calendar', false)
      ui.Calendar(title, current, Callback)
    elseif get(it, 'typed', false)
      TypeDate(title, Callback)
    else
      Callback(it.days)
    endif
  })
enddef

def TypeDate(title: string, Callback: func)
  ui.Input(title, '', (text) => {
    var d = date.Parse(text)
    if date.Valid(d)
      Callback(d)
    elseif trim(text) != ''
      util.Notify('could not read the date “' .. text .. '”', 'PlanitDanger')
    endif
  }, 'tomorrow, fri, +3d, 2w, 12/25, dec 25…')
enddef

# ------------------------------------------------------------ navigation

def HeadingItems(heads: list<dict<any>>, with_file: bool): list<dict<any>>
  var items: list<dict<any>> = []
  for h in heads
    var label = join(h.path + [h.title], ' ' .. I('crumb') .. ' ')
    var it = {
      icon: h.state != '' ? config.StateIcon(h.state) : I('h' .. min([h.level, 6])),
      icon_hl: h.state != '' ? config.StateGroup(h.state) : 'PlanitH' .. min([h.level, 6]),
      text: with_file ? label : repeat('  ', h.level - 1) .. h.title,
      hint: with_file ? store.Display(get(h, 'file', '')) : h.state,
    }
    add(items, extend(it, {file: get(h, 'file', ''), lnum: h.lnum, title: h.title, level: h.level}))
  endfor
  return items
enddef

export def JumpTo(file: string, lnum: number)
  if file != '' && fnamemodify(file, ':p') != expand('%:p')
    execute 'edit ' .. fnameescape(file)
  endif
  cursor(lnum, 1)
  normal! zvzz
enddef

export def JumpToHeading(all: bool)
  var heads = all ? store.AllHeadings() : parse.ParseLines(getline(1, '$'))
  if empty(heads)
    util.Notify('no headings yet')
    return
  endif
  ui.Pick(HeadingItems(heads, all), {title: all ? 'All headings' : 'Jump to heading',
    placeholder: 'Search headings'}, (it) => JumpTo(it.file, it.lnum))
enddef

export def SearchTasks()
  var tasks = store.Tasks()
  var open = filter(copy(tasks), (_, t) => !config.IsDone(t.state))
  var closed = filter(copy(tasks), (_, t) => config.IsDone(t.state))
  var items: list<dict<any>> = []
  for t in open + closed
    add(items, {
      icon: config.StateIcon(t.state), icon_hl: config.StateGroup(t.state),
      text: (t.priority == '' ? '' : '[' .. t.priority .. '] ') .. t.title
        .. (empty(t.tags) ? '' : '  #' .. join(t.tags, ' #')),
      hint: store.Display(t.file) .. (empty(t.path) ? '' : ' ' .. I('crumb') .. ' ' .. t.path[-1]),
      file: t.file, lnum: t.lnum,
    })
  endfor
  if empty(items)
    util.Notify('no tasks found, add one from the dashboard (:Planit)')
    return
  endif
  ui.Pick(items, {title: 'Tasks', placeholder: 'Search every task', height: 15,
    width: min([100, &columns - 8])}, (it) => JumpTo(it.file, it.lnum))
enddef

export def OpenFile()
  var items: list<dict<any>> = []
  for f in store.Files()
    var heads = store.Headings(f)
    var open = len(filter(copy(heads), (_, h) => h.state != '' && !config.IsDone(h.state)))
    add(items, {icon: '▤', text: store.Display(f), hint: open > 0 ? open .. ' open' : '', file: f})
  endfor
  ui.Pick(items, {title: 'Plan files', placeholder: 'Find or create a file', create: true}, (it) => {
    var file = get(it, 'file', '')
    if get(it, 'create', false)
      var name = substitute(trim(it.query), '\.plan$', '', '') .. '.plan'
      file = name =~ '^[~/]' ? expand(name) : config.Home() .. '/' .. name
      store.EnsureFile(file, ['* ' .. fnamemodify(file, ':t:r'), ''])
    endif
    JumpTo(file, 1)
  })
enddef

# ------------------------------------------------------------------ links

export def LinkUnderCursor(): string
  var text = getline('.')
  var col = col('.') - 1
  for pat in ['\[\[\([^]]*\)\]\%(\[[^]]*\]\)\?\]', '\%(https\?\|file\)://[^[:space:])\]>]\+']
    var start = 0
    while true
      var [m, s, e] = matchstrpos(text, pat, start)
      if s < 0
        break
      endif
      if col >= s && col < e
        var inner = matchlist(m, '^\[\[\([^]]*\)\]')
        return empty(inner) ? m : inner[1]
      endif
      start = e
    endwhile
  endfor
  return ''
enddef

export def OpenLink(target: string)
  if target =~ '^\a\+://'
    if exists(':Open') == 2
      execute 'Open ' .. fnameescape(target)
    else
      var cmd = has('mac') ? 'open' : has('win32') ? 'explorer' : 'xdg-open'
      job_start([cmd, target])
    endif
    return
  endif
  var file = matchstr(target, '^[^:*]*\ze\%(::\)\?')
  var heading = matchstr(target, '\%(^\|::\)\*\zs.*$')
  if file != ''
    var path = file =~ '^[~/]' ? expand(file) : expand('%:p:h') .. '/' .. file
    if !filereadable(path) && filereadable(path .. '.plan')
      path ..= '.plan'
    endif
    execute 'edit ' .. fnameescape(path)
  endif
  if heading != ''
    var pat = '^\*\+\s\+\%(\u\+:\?\s\+\)\?\%(\[#.\]\s\+\)\?\V' .. escape(heading, '\')
    if search(pat, 'cw') == 0
      util.Notify('heading not found: ' .. heading, 'PlanitDanger')
    else
      normal! zvzz
    endif
  endif
enddef

# ------------------------------------------------------- capture & daily

export def Capture(text = '')
  var Save = (title: string) => {
    if trim(title) == ''
      return
    endif
    var file = store.InboxFile()
    store.EnsureFile(file, ['* Inbox', ''])
    var buf = store.EnsureBuf(file)
    var head = 0
    for h in parse.ParseLines(getbufline(buf, 1, '$'))
      if h.level == 1 && h.title ==? 'Inbox'
        head = h.lnum
        break
      endif
    endfor
    if head == 0
      head = actions.AddHeading(buf, 0, 'top', 'Inbox')
    endif
    actions.AddHeading(buf, head, 'child', trim(title), config.TodoState())
    actions.Save(buf)
    render.Schedule(buf)
    util.Notify('captured “' .. trim(title) .. '” to the inbox')
  }
  if trim(text) != ''
    Save(text)
  else
    ui.Input('Capture a task', '', Save, 'Lands in your inbox')
  endif
enddef

export def OpenToday()
  var today = date.Today()
  var file = store.DailyFile(date.Iso(today))
  if filereadable(file)
    JumpTo(file, 1)
    return
  endif
  var lines = ['* ' .. date.Long(today), '']
  var prev = PreviousDaily(file)
  var carry = prev == '' ? [] : OpenSubtrees(prev)
  var Create = (take: bool) => {
    var body = copy(lines)
    if take
      for c in carry
        body += c.lines
      endfor
      # mark the originals as moved, like a bullet journal migration
      var moved = index(config.StateNames(), 'MOVE') >= 0 ? 'MOVE' : config.DoneState()
      var buf = store.EnsureBuf(prev)
      for c in reverse(copy(carry))
        var l = store.Locate(buf, c.head)
        if l > 0
          actions.SetState(buf, l, moved)
        endif
      endfor
      actions.Save(buf)
    endif
    store.EnsureFile(file, body)
    JumpTo(file, 1)
  }
  if empty(carry)
    Create(false)
    return
  endif
  var n = len(carry)
  ui.Menu(printf('%d open task%s in %s', n, n == 1 ? '' : 's', fnamemodify(prev, ':t:r')), [
    {icon: I('box_move'), icon_hl: 'PlanitAccent', text: 'Carry ' .. (n == 1 ? 'it' : 'them') .. ' over', take: true},
    {icon: I('add'), text: 'Start fresh', take: false},
  ], (it) => Create(it.take), {at_cursor: false})
enddef

def PreviousDaily(file: string): string
  var dir = fnamemodify(file, ':h')
  var name = fnamemodify(file, ':t')
  var older = filter(glob(dir .. '/*.plan', true, true), (_, f) => fnamemodify(f, ':t') < name)
  return empty(older) ? '' : sort(older)[-1]
enddef

# open tasks of a daily note with their subtree, relevelled to level 2
def OpenSubtrees(file: string): list<dict<any>>
  var lines = readfile(file)
  var out: list<dict<any>> = []
  var skip_until = 0
  for h in parse.ParseLines(lines)
    if h.lnum <= skip_until || h.state == '' || config.IsDone(h.state)
      continue
    endif
    var delta = 2 - h.level
    var block = mapnew(lines[h.lnum - 1 : h.end - 1], (_, t) => {
      var lv = parse.HeadlineLevel(t)
      return lv > 0 ? repeat('*', max([1, lv + delta])) .. strpart(t, lv) : t
    })
    while !empty(block) && block[-1] =~ '^\s*$'
      remove(block, -1)
    endwhile
    add(out, {head: h, lines: block})
    skip_until = h.end
  endfor
  return out
enddef
