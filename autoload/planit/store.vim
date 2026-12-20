vim9script
# planit.vim - finding plan files and reading tasks across all of them

import './config.vim'
import './parse.vim'

var cache: dict<dict<any>> = {}

export def FindBuf(file: string): number
  for b in getbufinfo()
    if b.name == file
      return b.bufnr
    endif
  endfor
  return -1
enddef

# Buffer for `file`, loaded (without displaying it).
export def EnsureBuf(file: string): number
  var b = FindBuf(file)
  if b < 0
    b = bufadd(file)
  endif
  if !bufloaded(b)
    bufload(b)
  endif
  return b
enddef

export def Register(file: string)
  if file == '' || !filereadable(file)
    return
  endif
  var reg = config.Registry()
  var entries = filereadable(reg) ? readfile(reg) : []
  if index(entries, file) < 0
    writefile([file], reg, 'a')
  endif
enddef

# All known plan files: everything under g:planit_home, the registry (plus
# the one kept by the original plan.vim) and any loaded plan buffers.
export def Files(): list<string>
  var cands: list<string> = []
  var home = config.Home()
  if isdirectory(home)
    cands += glob(home .. '/**/*.plan', true, true)
  endif
  for reg in [config.Registry(), config.LegacyRegistry()]
    if reg != '' && filereadable(reg)
      cands += readfile(reg)
    endif
  endfor
  for b in getbufinfo({bufloaded: 1})
    if b.name != '' && getbufvar(b.bufnr, '&filetype') == 'planit'
      add(cands, b.name)
    endif
  endfor
  var seen: dict<bool> = {}
  var out: list<string> = []
  for f in cands
    if f == ''
      continue
    endif
    var full = fnamemodify(f, ':p')
    if has_key(seen, full) || !filereadable(full)
      continue
    endif
    seen[full] = true
    add(out, full)
  endfor
  return out
enddef

export def Lines(file: string): list<string>
  var b = FindBuf(file)
  if b > 0 && bufloaded(b)
    return getbufline(b, 1, '$')
  endif
  return filereadable(file) ? readfile(file) : []
enddef

# Parsed headings of one file, cached on buffer changedtick / file mtime.
export def Headings(file: string): list<dict<any>>
  var b = FindBuf(file)
  var key = b > 0 && bufloaded(b)
    ? 'b' .. getbufvar(b, 'changedtick')
    : 'f' .. getftime(file)
  if has_key(cache, file) && cache[file].key == key
    return cache[file].heads
  endif
  var heads = parse.ParseLines(Lines(file))
  for h in heads
    h.file = file
  endfor
  cache[file] = {key: key, heads: heads}
  return heads
enddef

export def AllHeadings(): list<dict<any>>
  var out: list<dict<any>> = []
  for f in Files()
    out += Headings(f)
  endfor
  return out
enddef

export def Tasks(): list<dict<any>>
  return filter(AllHeadings(), (_, h) => h.state != '')
enddef

export def AllTags(): list<string>
  var seen: dict<bool> = {}
  for h in AllHeadings()
    for t in h.tags
      seen[t] = true
    endfor
  endfor
  return sort(keys(seen))
enddef

# Short display name: relative to g:planit_home when inside it.
export def Display(file: string): string
  var home = config.Home() .. '/'
  var name = stridx(file, home) == 0 ? strpart(file, len(home)) : fnamemodify(file, ':t')
  return substitute(name, '\.plan$', '', '')
enddef

# Find the current line of a task that may have moved since it was read.
export def Locate(buf: number, task: dict<any>): number
  var lines = getbufline(buf, 1, '$')
  if task.lnum <= len(lines)
    var h = parse.ParseHeadline(lines[task.lnum - 1])
    if !empty(h) && h.title ==# task.title
      return task.lnum
    endif
  endif
  for i in range(len(lines))
    var h = parse.ParseHeadline(lines[i])
    if !empty(h) && h.title ==# task.title && h.level == task.level
      return i + 1
    endif
  endfor
  return 0
enddef

export def InboxFile(): string
  return expand(get(g:, 'planit_inbox', config.Home() .. '/inbox.plan'))
enddef

export def DailyFile(days: string): string
  return expand(get(g:, 'planit_daily_dir', config.Home() .. '/daily')) .. '/' .. days .. '.plan'
enddef

export def EnsureFile(file: string, lines: list<string>)
  if !filereadable(file)
    mkdir(fnamemodify(file, ':h'), 'p')
    writefile(lines, file)
    Register(file)
  endif
enddef
