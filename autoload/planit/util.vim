vim9script
# planit.vim - small helpers for building styled lines

# A global text property type that paints with highlight group `hl`.
export def PropType(hl: string): string
  var name = 'planit_hl_' .. hl
  if empty(prop_type_get(name))
    prop_type_add(name, {highlight: hl, combine: true})
  endif
  return name
enddef

# Build {text, props} from [[text, hl], ...] segments. An empty hl leaves the
# segment unstyled. The result can be handed straight to popup_settext().
export def Seg(parts: list<list<string>>): dict<any>
  var text = ''
  var props: list<dict<any>> = []
  for part in parts
    var t = part[0]
    var hl = len(part) > 1 ? part[1] : ''
    if hl != '' && t != ''
      add(props, {col: len(text) + 1, length: len(t), type: PropType(hl)})
    endif
    text ..= t
  endfor
  return {text: text, props: props}
enddef

export def Width(s: string): number
  return strdisplaywidth(s)
enddef

export def Trunc(s: string, width: number, ellipsis = '…'): string
  if width <= 0
    return ''
  endif
  if strdisplaywidth(s) <= width
    return s
  endif
  var out = ''
  for ch in split(s, '\zs')
    if strdisplaywidth(out .. ch .. ellipsis) > width
      break
    endif
    out ..= ch
  endfor
  return out .. ellipsis
enddef

export def Pad(s: string, width: number): string
  return s .. repeat(' ', max([0, width - strdisplaywidth(s)]))
enddef

export def PadLeft(s: string, width: number): string
  return repeat(' ', max([0, width - strdisplaywidth(s)])) .. s
enddef

export def ApplyProps(buf: number, lnum: number, props: list<dict<any>>)
  for p in props
    if p.length > 0
      prop_add(lnum, p.col, {length: p.length, type: p.type, bufnr: buf})
    endif
  endfor
enddef

export def Notify(msg: string, hl = 'PlanitAccent')
  redraw
  execute 'echohl ' .. hl
  echomsg 'planit: ' .. msg
  echohl None
enddef
