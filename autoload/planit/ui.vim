vim9script
# planit.vim - popup widgets: menus, fuzzy pickers, text input, calendar
#
# Every widget is driven the same way: arrows (or j/k in menus) to move,
# <Enter> to choose, <Esc> to back out. Nothing else needs to be learned.

import './config.vim'
import './date.vim'
import './util.vim'

var pickers: dict<dict<any>> = {}

const BORDER = ['─', '│', '─', '│', '╭', '╮', '╯', '╰']
const ASCII_BORDER = ['-', '|', '-', '|', '+', '+', '+', '+']

def BaseOptions(title: string): dict<any>
  return {
    title: title == '' ? '' : ' ' .. title .. ' ',
    border: [],
    borderchars: config.Unicode() ? BORDER : ASCII_BORDER,
    borderhighlight: ['PlanitBorder'],
    highlight: 'PlanitFloat',
    padding: [0, 1, 0, 1],
    mapping: false,
    wrap: false,
    scrollbar: false,
    zindex: 200,
  }
enddef

# Place a popup of `height` x `width` next to the cursor, flipping above it
# when there is no room below.
def CursorPosition(height: number, width: number): dict<any>
  var sp = screenpos(win_getid(), line('.'), col('.'))
  var row = sp.row > 0 ? sp.row : screenrow()
  var col = sp.col > 0 ? sp.col : screencol()
  var total = height + 2
  var lnum = row + total < &lines - 1 ? row + 1 : max([1, row - total])
  return {pos: 'topleft', line: lnum, col: max([1, min([col, &columns - width - 3])])}
enddef

# Show a list to choose from.
#
# items: [{text, icon?, icon_hl?, hint?, hint_hl?, sep?}]; any other keys are
#        handed back untouched to the callback.
# opts:
#   title       popup title
#   prompt      show the fuzzy search line (default true)
#   placeholder text shown in an empty prompt
#   query       initial query
#   input       free text entry: callback gets {query: ...}
#   create      offer "Create <query>" when nothing matches exactly
#   at_cursor   open next to the cursor instead of centered
#   height      max visible rows (default 12)
#   width       fixed width
#   select      index of the initially selected item
export def Pick(items: list<dict<any>>, opts: dict<any>, Callback: func)
  var p: dict<any> = {
    items: items,
    opts: opts,
    Cb: Callback,
    query: get(opts, 'query', ''),
    prompt: get(opts, 'prompt', true),
    input: get(opts, 'input', false),
    create: get(opts, 'create', false),
    sel: 0,
    offset: 0,
    shown: [],
    pos: [],
  }
  p.height = (empty(items) && !p.create) ? 0 : max([1, min([len(items), get(opts, 'height', 12)])])
  p.width = get(opts, 'width', MeasureWidth(p))
  var total = (p.prompt ? 1 : 0) + (p.prompt && p.height > 0 ? 1 : 0) + p.height

  var popts = BaseOptions(get(opts, 'title', ''))
  extend(popts, {
    minwidth: p.width, maxwidth: p.width,
    minheight: total, maxheight: total,
    filter: (id, key) => Filter(id, key),
    callback: (id, result) => OnClose(id, result),
  })
  if get(opts, 'at_cursor', false)
    extend(popts, CursorPosition(total, p.width))
  else
    # anchor the top so the prompt stays put while the list shrinks
    extend(popts, {pos: 'topleft', line: max([1, (&lines - total - 2) / 2]),
      col: max([1, (&columns - p.width - 4) / 2 + 1])})
  endif

  p.id = popup_create('', popts)
  pickers[p.id] = p
  Refilter(p)
  if has_key(opts, 'select')
    p.sel = opts.select
    Scroll(p)
  endif
  Render(p)
enddef

# A menu is a picker without the search line; j/k move.
export def Menu(title: string, items: list<dict<any>>, Callback: func, opts: dict<any> = {})
  Pick(items, extend({title: title, prompt: false, at_cursor: true}, opts), Callback)
enddef

export def Input(title: string, default: string, Callback: func, placeholder = '')
  Pick([], {
    title: title,
    input: true,
    query: default,
    placeholder: placeholder,
    width: max([46, strdisplaywidth(title) + 8, strdisplaywidth(default) + 8]),
  }, (r) => Callback(r.query))
enddef

export def Confirm(question: string, Callback: func, yes = 'Yes', no = 'No')
  Menu(question, [
    {icon: config.Unicode() ? '✕' : 'x', text: no, value: false},
    {icon: config.Unicode() ? '✔' : 'v', text: yes, value: true, icon_hl: 'PlanitDanger'},
  ], (it) => {
    if it.value
      Callback()
    endif
  }, {at_cursor: false})
enddef

def MeasureWidth(p: dict<any>): number
  var w = strdisplaywidth(get(p.opts, 'title', '')) + 6
  for it in p.items
    var row = 4 + strdisplaywidth(get(it, 'icon', '')) + strdisplaywidth(it.text)
    if get(it, 'hint', '') != ''
      row += strdisplaywidth(it.hint) + 3
    endif
    w = max([w, row])
  endfor
  w = max([w, strdisplaywidth(get(p.opts, 'placeholder', '')) + 6, 28])
  return min([w, &columns - 8])
enddef

def Selectable(it: dict<any>): bool
  return !get(it, 'sep', false)
enddef

def Refilter(p: dict<any>)
  if p.query == '' || p.input
    p.shown = copy(p.items)
    p.pos = []
  else
    var cands = filter(copy(p.items), (_, v) => Selectable(v))
    var res = matchfuzzypos(cands, p.query, {key: 'text'})
    p.shown = res[0]
    p.pos = res[1]
  endif
  if p.create && p.query != '' && !p.input
    var exact = !empty(filter(copy(p.shown), (_, v) => v.text ==? p.query))
    if !exact
      add(p.shown, {icon: config.Icon('add'), icon_hl: 'PlanitAccent',
        text: 'Create “' .. p.query .. '”', create: true, query: p.query})
    endif
  endif
  p.sel = 0
  while p.sel < len(p.shown) && !Selectable(p.shown[p.sel])
    p.sel += 1
  endwhile
  p.offset = 0
enddef

def Move(p: dict<any>, delta: number)
  var n = len(p.shown)
  if n == 0
    return
  endif
  var i = p.sel
  for _ in range(n)
    i = (i + delta + n) % n
    if Selectable(p.shown[i])
      break
    endif
  endfor
  p.sel = i
  Scroll(p)
enddef

def Scroll(p: dict<any>)
  if p.sel < p.offset
    p.offset = p.sel
  elseif p.sel >= p.offset + p.height
    p.offset = p.sel - p.height + 1
  endif
  # keep a leading separator visible when the first item is selected
  if p.offset == 1 && !Selectable(p.shown[0])
    p.offset = 0
  endif
enddef

def Render(p: dict<any>)
  var lines: list<dict<any>> = []
  var W = p.width
  if p.prompt
    var prompt = ' ' .. config.Icon('prompt') .. ' '
    if p.query == '' && get(p.opts, 'placeholder', '') != ''
      add(lines, util.Seg([[prompt, 'PlanitPrompt'], [config.Icon('cursor'), 'PlanitCursor'],
        [p.opts.placeholder, 'PlanitDim']]))
    else
      add(lines, util.Seg([[prompt, 'PlanitPrompt'], [p.query, ''], [config.Icon('cursor'), 'PlanitCursor']]))
    endif
    if p.height > 0
      add(lines, util.Seg([[repeat(config.Icon('sep'), W), 'PlanitBorder']]))
    endif
  endif

  if p.height > 0 && empty(p.shown)
    add(lines, util.Seg([['   No matches', 'PlanitDim']]))
  endif
  var last = min([p.offset + p.height, len(p.shown)]) - 1
  for i in range(p.offset, last)
    add(lines, Row(p, i))
  endfor
  popup_setoptions(p.id, {minheight: len(lines), maxheight: len(lines)})
  popup_settext(p.id, lines)
enddef

def Row(p: dict<any>, i: number): dict<any>
  var it = p.shown[i]
  var W = p.width
  if !Selectable(it)
    var label = it.text == '' ? '' : ' ' .. it.text .. ' '
    var rule = repeat(config.Icon('sep'), max([0, W - strdisplaywidth(label) - 2]))
    return util.Seg([[' ' .. config.Icon('sep') .. label .. rule, 'PlanitDim']])
  endif

  var selected = i == p.sel
  var mark = selected ? config.Icon('sel') : ' '
  var icon = get(it, 'icon', '')
  var hint = get(it, 'hint', '')
  var left = mark .. ' ' .. (icon == '' ? '' : icon .. ' ')
  var hintw = hint == '' ? 0 : strdisplaywidth(hint) + 2
  var text = util.Trunc(it.text, W - strdisplaywidth(left) - hintw - 1)
  var gap = W - strdisplaywidth(left .. text) - hintw
  var body = left .. text .. repeat(' ', max([1, gap])) .. (hint == '' ? '' : hint .. ' ')

  var props: list<dict<any>> = []
  var bytecol = 1
  add(props, {col: bytecol, length: len(mark), type: util.PropType('PlanitAccent')})
  if icon != ''
    add(props, {col: len(mark) + 2, length: len(icon),
      type: util.PropType(get(it, 'icon_hl', 'PlanitIcon'))})
  endif
  if i < len(p.pos)
    var nchars = strcharlen(text)
    for cpos in p.pos[i]
      if cpos < nchars - 1 || text ==# it.text
        add(props, {col: len(left) + byteidx(text, cpos) + 1,
          length: len(strcharpart(text, cpos, 1)), type: util.PropType('PlanitMatch')})
      endif
    endfor
  endif
  if hint != ''
    add(props, {col: len(body) - len(hint), length: len(hint),
      type: util.PropType(get(it, 'hint_hl', 'PlanitDim'))})
  endif
  if selected
    insert(props, {col: 1, length: len(body), type: util.PropType('PlanitSel')})
  endif
  return {text: body, props: props}
enddef

def Accept(p: dict<any>)
  if p.input
    popup_close(p.id, {query: p.query})
  elseif !empty(p.shown) && Selectable(p.shown[p.sel])
    popup_close(p.id, p.shown[p.sel])
  endif
enddef

def Filter(id: number, key: string): bool
  if !has_key(pickers, id)
    return false
  endif
  var p = pickers[id]
  var typing = p.prompt || p.input
  if key == "\<Esc>" || key == "\<C-c>" || (!typing && key == 'q')
    popup_close(id, -1)
  elseif key == "\<CR>" || key == "\<NL>" || key == "\<kEnter>" || (!typing && key == ' ')
    Accept(p)
    return true
  elseif key == "\<Down>" || key == "\<C-n>" || key == "\<C-j>" || key == "\<Tab>"
      || key == "\<ScrollWheelDown>" || (!typing && key == 'j')
    Move(p, 1)
  elseif key == "\<Up>" || key == "\<C-p>" || key == "\<C-k>" || key == "\<S-Tab>"
      || key == "\<ScrollWheelUp>" || (!typing && key == 'k')
    Move(p, -1)
  elseif key == "\<PageDown>" || key == "\<C-d>"
    Move(p, max([1, p.height - 1]))
  elseif key == "\<PageUp>" || key == "\<C-u>" && !typing
    Move(p, -max([1, p.height - 1]))
  elseif !typing
    return true
  elseif key == "\<BS>" || key == "\<C-h>"
    p.query = strcharpart(p.query, 0, strcharlen(p.query) - 1)
    Refilter(p)
  elseif key == "\<C-u>"
    p.query = ''
    Refilter(p)
  elseif key == "\<C-w>"
    p.query = substitute(p.query, '\S*\s*$', '', '')
    Refilter(p)
  elseif strcharlen(key) == 1 && key >= ' '
    p.query ..= key
    Refilter(p)
  endif
  if has_key(pickers, id)
    Render(p)
  endif
  return true
enddef

def OnClose(id: number, result: any)
  if !has_key(pickers, id)
    return
  endif
  var p = remove(pickers, id)
  if type(result) == v:t_dict
    var F: func = p.Cb
    F(result)
  endif
enddef

# ---------------------------------------------------------------- calendar

var cals: dict<dict<any>> = {}

# Month view date picker. Callback receives the chosen day number.
export def Calendar(title: string, initial: number, Callback: func)
  var start = date.Valid(initial) ? initial : date.Today()
  var popts = BaseOptions(title)
  extend(popts, {
    pos: 'center',
    minwidth: 22, maxwidth: 22,
    minheight: 10, maxheight: 10,
    filter: (id, key) => CalFilter(id, key),
    callback: (id, result) => CalClose(id, result),
  })
  var id = popup_create('', popts)
  cals[id] = {id: id, sel: start, Cb: Callback}
  CalRender(cals[id])
enddef

def CalRender(c: dict<any>)
  var [y, m, d] = date.ToCivil(c.sel)
  var first = date.FromCivil(y, m, 1)
  var ws = config.WeekStart()
  var today = date.Today()
  var lines: list<dict<any>> = []

  var head = date.MonthTitle(y, m)
  var lpad = (20 - strdisplaywidth(head)) / 2
  add(lines, util.Seg([[repeat(' ', lpad) .. ' ', ''], ['‹', 'PlanitDim'], [' ' .. head .. ' ', 'PlanitTitle'], ['›', 'PlanitDim']]))
  var names = []
  for i in range(7)
    add(names, strpart(date.DayName(ws + i), 0, 2))
  endfor
  add(lines, util.Seg([[' ' .. join(names, ' '), 'PlanitDim']]))

  var lead = (date.Weekday(first) - ws + 7) % 7
  var day = first - lead
  for _ in range(6)
    var parts: list<list<string>> = [[' ', '']]
    for col in range(7)
      var [yy, mm, dd] = date.ToCivil(day)
      var label = printf('%2d', dd)
      var hl = mm != m ? 'PlanitFaint' : (col >= 5 && ws == 1 ? 'PlanitDim' : '')
      if day == today
        hl = 'PlanitToday'
      endif
      if day == c.sel
        hl = 'PlanitSel'
      endif
      add(parts, [label, hl])
      if col < 6
        add(parts, [' ', ''])
      endif
      day += 1
    endfor
    add(lines, util.Seg(parts))
  endfor
  add(lines, util.Seg([[' ←→↑↓ move  ‹ › month', 'PlanitFaint']]))
  add(lines, util.Seg([[' t today   ⏎ choose', 'PlanitFaint']]))
  popup_settext(c.id, lines)
enddef

def CalFilter(id: number, key: string): bool
  if !has_key(cals, id)
    return false
  endif
  var c = cals[id]
  if key == "\<Esc>" || key == 'q' || key == "\<C-c>"
    popup_close(id, -1)
    return true
  elseif key == "\<CR>" || key == ' ' || key == "\<kEnter>"
    popup_close(id, c.sel)
    return true
  elseif key == "\<Left>" || key == 'h'
    c.sel -= 1
  elseif key == "\<Right>" || key == 'l'
    c.sel += 1
  elseif key == "\<Up>" || key == 'k'
    c.sel -= 7
  elseif key == "\<Down>" || key == 'j'
    c.sel += 7
  elseif key == '<' || key == ',' || key == "\<PageUp>" || key == 'H'
    c.sel = date.AddMonths(c.sel, -1)
  elseif key == '>' || key == '.' || key == "\<PageDown>" || key == 'L'
    c.sel = date.AddMonths(c.sel, 1)
  elseif key == 't'
    c.sel = date.Today()
  endif
  CalRender(c)
  return true
enddef

def CalClose(id: number, result: any)
  if !has_key(cals, id)
    return
  endif
  var c = remove(cals, id)
  if type(result) == v:t_number && result != -1
    var F: func = c.Cb
    F(result)
  endif
enddef
