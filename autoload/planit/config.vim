vim9script
# planit.vim - user options, task states and icon sets

const DEFAULT_STATES: list<dict<any>> = [
  {name: 'TODO',  done: false, icon: '○'},
  {name: 'DOING', done: false, icon: '◐'},
  {name: 'WAIT',  done: false, icon: '◷'},
  {name: 'DONE',  done: true,  icon: '✔'},
  {name: 'WONT',  done: true,  icon: '✕'},
  {name: 'MOVE',  done: true,  icon: '➜'},
]

# states from the original plan.vim that are still recognised
const LEGACY_STATES: dict<string> = {NEIN: 'WONT'}

const UNICODE: dict<string> = {
  logo: '◉',
  h1: '◉', h2: '◈', h3: '◆', h4: '◇', h5: '▸', h6: '▹',
  box: '☐', box_done: '☑', box_wont: '☒', box_move: '➜', bullet: '•',
  bar: '━', overdue: '▲', today: '★', upcoming: '◷', open: '≡', done: '✔',
  open_group: '▾', closed_group: '▸', add: '+', search: '⌕', filter: '⚑',
  note: '✎', refresh: '↻', deadline: '⚑', scheduled: '◷', link: '↗',
  prompt: '❯', cursor: '▏', sel: '▌', sep: '─', ellipsis: '…', dot: '·',
  crumb: '›', indent: ' ',
}

const ASCII: dict<string> = {
  logo: '@',
  h1: '*', h2: '+', h3: '-', h4: '.', h5: '>', h6: '>',
  box: 'o', box_done: 'x', box_wont: '-', box_move: '>', bullet: '-',
  bar: '=', overdue: '!', today: '*', upcoming: '~', open: '=', done: 'x',
  open_group: 'v', closed_group: '>', add: '+', search: '/', filter: '#',
  note: '~', refresh: '@', deadline: '!', scheduled: '~', link: '>',
  prompt: '>', cursor: '_', sel: '>', sep: '-', ellipsis: '~', dot: '.',
  crumb: '>', indent: ' ',
}

export def Unicode(): bool
  return &encoding == 'utf-8' && empty(get(g:, 'planit_ascii', 0))
enddef

export def Icon(name: string): string
  var custom: dict<string> = get(g:, 'planit_icons', {})
  if has_key(custom, name)
    return custom[name]
  endif
  var set = Unicode() ? UNICODE : ASCII
  return get(set, name, '')
enddef

export def States(): list<dict<any>>
  return get(g:, 'planit_states', DEFAULT_STATES)
enddef

export def StateNames(): list<string>
  return mapnew(States(), (_, s) => s.name) + keys(LEGACY_STATES)
enddef

# Map a legacy keyword onto the state it behaves like.
export def Canonical(name: string): string
  return get(LEGACY_STATES, name, name)
enddef

export def StateInfo(name: string): dict<any>
  var canon = Canonical(name)
  for s in States()
    if s.name == canon
      return s
    endif
  endfor
  return {}
enddef

export def IsDone(name: string): bool
  return get(StateInfo(name), 'done', false)
enddef

export def StateIcon(name: string): string
  if !Unicode()
    return IsDone(name) ? 'x' : 'o'
  endif
  return get(StateInfo(name), 'icon', '○')
enddef

export def StateGroup(name: string): string
  return 'PlanitState' .. Canonical(name)
enddef

export def TodoState(): string
  for s in States()
    if !s.done
      return s.name
    endif
  endfor
  return 'TODO'
enddef

export def DoneState(): string
  for s in States()
    if s.done
      return s.name
    endif
  endfor
  return 'DONE'
enddef

export def Home(): string
  var home = fnamemodify(expand(get(g:, 'planit_home', '~/planit')), ':p')
  return substitute(home, '[/\\]$', '', '')
enddef

export def Registry(): string
  return expand(get(g:, 'planit_registry', '~/.planit_registry'))
enddef

# the registry written by the original plan.vim plugin
export def LegacyRegistry(): string
  if empty(get(g:, 'planit_legacy_registry', 1))
    return ''
  endif
  return expand('~/.plan_registry')
enddef

export def Autosave(): bool
  return !empty(get(g:, 'planit_autosave', 1))
enddef

export def WeekStart(): number
  return get(g:, 'planit_week_start', 1)
enddef
