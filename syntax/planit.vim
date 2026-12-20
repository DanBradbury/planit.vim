vim9script
# planit.vim - syntax: headings drawn as bullets, states as icons, checkboxes
# as boxes, links reduced to their description

if exists('b:current_syntax')
  finish
endif

import autoload 'planit/config.vim'

var states = config.StateNames()
var done_states = filter(copy(states), (_, s) => config.IsDone(s))
# leading stars collapse to an indent; a no-break space keeps the cell width
var indent = config.Unicode() ? " " : ' '

def Cchar(icon: string): string
  return icon == ' ' ? " " : icon
enddef

# ---------------------------------------------------------------- lists
# (defined before headings so that "* [ ]" at column 0 stays a heading)

syntax match planitBullet /\%(^\s*\)\@<=[-+]\ze\s\+\%(\[[ xX>-]\]\)\@!/ conceal cchar=•
execute 'syntax match planitBox /\%(^\s*\)\@<=\%([-+*]\|\d\+[.)]\)\s\+\[ \]/ conceal cchar=' .. Cchar(config.Icon('box'))
syntax match planitBoxDoneLine /^\s*\%([-+*]\|\d\+[.)]\)\s\+\[[xX]\].*$/ contains=planitBoxDone,@planitInline
syntax match planitBoxWontLine /^\s*\%([-+*]\|\d\+[.)]\)\s\+\[-\].*$/ contains=planitBoxWont,@planitInline
syntax match planitBoxMoveLine /^\s*\%([-+*]\|\d\+[.)]\)\s\+\[>\].*$/ contains=planitBoxMove,@planitInline
execute 'syntax match planitBoxDone /\%(^\s*\)\@<=\%([-+*]\|\d\+[.)]\)\s\+\[[xX]\]/ contained conceal cchar=' .. Cchar(config.Icon('box_done'))
execute 'syntax match planitBoxWont /\%(^\s*\)\@<=\%([-+*]\|\d\+[.)]\)\s\+\[-\]/ contained conceal cchar=' .. Cchar(config.Icon('box_wont'))
execute 'syntax match planitBoxMove /\%(^\s*\)\@<=\%([-+*]\|\d\+[.)]\)\s\+\[>\]/ contained conceal cchar=' .. Cchar(config.Icon('box_move'))

# ------------------------------------------------------------- headings

for lvl in range(1, 6)
  var stars = lvl < 6 ? '\*\{' .. lvl .. '}' : '\*\{6,}'
  execute 'syntax match planitH' .. lvl .. ' /^' .. stars .. '\s.*$/ contains=@planitHeadParts'
  var lead = lvl == 1 ? '^' : '\%(^\*\{' .. (lvl - 1) .. (lvl < 6 ? '}' : ',}') .. '\)\@<='
  execute 'syntax match planitBullet' .. lvl .. ' /' .. lead .. '\*\ze\s/ contained conceal cchar=' .. Cchar(config.Icon('h' .. lvl))
endfor
execute 'syntax match planitLeadStar /\%(^\**\)\@<=\*\ze\*/ contained conceal cchar=' .. indent

for s in states
  # the last star of a task heading becomes the state icon
  execute 'syntax match planitStateBullet' .. s .. ' /\%(^\**\)\@<=\*\ze\s\+' .. s .. '\>/ contained conceal cchar='
    .. Cchar(config.StateIcon(s))
  execute 'syntax match planitState' .. s .. ' /\%(^\*\+\s\+\)\@<=' .. s .. '\>:\?/ contained'
  execute 'highlight default link planitState' .. s .. ' ' .. config.StateGroup(s)
  execute 'highlight default link planitStateBullet' .. s .. ' ' .. config.StateGroup(s)
endfor

if !empty(done_states)
  # closed tasks: the title is struck through
  execute 'syntax match planitDoneHead /^\*\+\s\+\%(' .. join(done_states, '\|') .. '\)\>.*$/ contains=@planitHeadParts'
endif

syntax match planitPrioA /\[#A\]/ contained
syntax match planitPrioB /\[#B\]/ contained
syntax match planitPrioC /\[#C\]/ contained
syntax match planitTags /\s\zs:\%([^:[:space:]]\+:\)\+\s*$/ contained

# group name patterns only see groups that already exist, so this comes last
syntax cluster planitHeadParts contains=planitLeadStar,planitBullet1,planitBullet2,planitBullet3,planitBullet4,planitBullet5,planitBullet6,planitStateBullet.*,planitState.*,planitPrio.,planitTags,planitLink,planitUrl,planitStamp,planitCode

# ------------------------------------------------------------- planning

syntax match planitPlanning /^\s*\%(CLOSED\|SCHEDULED\|DEADLINE\):.*$/ contains=planitPlanKey,planitStamp
syntax match planitPlanKey /\%(CLOSED\|SCHEDULED\|DEADLINE\):/ contained
syntax match planitStamp /<\d\{4}-\d\d-\d\d[^>]*>/
syntax match planitStamp /\[\d\{4}-\d\d-\d\d[^]]*\]/

# --------------------------------------------------------------- inline

syntax cluster planitInline contains=planitLink,planitUrl,planitStamp,planitCode
syntax region planitLink matchgroup=planitLinkDelim start=/\[\[\%([^]]*\]\[\)\=/ end=/\]\]/ oneline concealends
syntax match planitUrl /\<\%(https\?\|file\):\/\/[^[:space:])\]>]\+/
syntax region planitCode matchgroup=planitCodeDelim start=/`/ end=/`/ oneline concealends
syntax match planitComment /^\s*#\%(\s.*\)\=$/
syntax match planitDirective /^\s*#+.*$/

# markdown-style headers from the original plan.vim
syntax match planitMdH1 /^#\s.*$/
syntax match planitMdH2 /^##\s.*$/

# ------------------------------------------------------------ highlight

highlight default link planitH1 PlanitH1
highlight default link planitH2 PlanitH2
highlight default link planitH3 PlanitH3
highlight default link planitH4 PlanitH4
highlight default link planitH5 PlanitH5
highlight default link planitH6 PlanitH6
for lvl in range(1, 6)
  execute 'highlight default link planitBullet' .. lvl .. ' PlanitH' .. lvl
endfor
highlight default link planitDoneHead PlanitDoneTitle
highlight default link planitPrioA PlanitPrioA
highlight default link planitPrioB PlanitPrioB
highlight default link planitPrioC PlanitPrioC
highlight default link planitTags PlanitTag
highlight default link planitPlanning PlanitMeta
highlight default link planitPlanKey PlanitMeta
highlight default link planitStamp PlanitStamp
highlight default link planitBullet PlanitBullet
highlight default link planitBox PlanitBox
highlight default link planitBoxDone PlanitBoxDone
highlight default link planitBoxWont PlanitMeta
highlight default link planitBoxMove PlanitAccent
highlight default link planitBoxDoneLine PlanitDoneTitle
highlight default link planitBoxWontLine PlanitDoneTitle
highlight default link planitBoxMoveLine PlanitMeta
highlight default link planitLink PlanitLink
highlight default link planitUrl PlanitLink
highlight default link planitCode PlanitCode
highlight default link planitComment PlanitMeta
highlight default link planitDirective PlanitMeta
highlight default link planitMdH1 PlanitH1
highlight default link planitMdH2 PlanitH2

b:current_syntax = 'planit'
