vim9script
# planit.vim - calendar math on day numbers (days since 1970-01-01)
#
# Everything is pure arithmetic so it behaves the same on every platform,
# strptime() is not available everywhere.

export const NONE = -999999

const WDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']
const WDAYS_LONG = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
const MONTHS_LONG = ['January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December']

export def Valid(days: number): bool
  return days != NONE
enddef

# Howard Hinnant's days_from_civil
export def FromCivil(y: number, m: number, d: number): number
  var yy = m <= 2 ? y - 1 : y
  var era = (yy >= 0 ? yy : yy - 399) / 400
  var yoe = yy - era * 400
  var mp = (m + 9) % 12
  var doy = (153 * mp + 2) / 5 + d - 1
  var doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  return era * 146097 + doe - 719468
enddef

export def ToCivil(days: number): list<number>
  var z = days + 719468
  var era = (z >= 0 ? z : z - 146096) / 146097
  var doe = z - era * 146097
  var yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  var y = yoe + era * 400
  var doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  var mp = (5 * doy + 2) / 153
  var d = doy - (153 * mp + 2) / 5 + 1
  var m = mp < 10 ? mp + 3 : mp - 9
  return [m <= 2 ? y + 1 : y, m, d]
enddef

# 0 = Sunday
export def Weekday(days: number): number
  return ((days % 7) + 7 + 4) % 7
enddef

export def DaysInMonth(y: number, m: number): number
  var next = m == 12 ? FromCivil(y + 1, 1, 1) : FromCivil(y, m + 1, 1)
  return next - FromCivil(y, m, 1)
enddef

export def AddMonths(days: number, n: number): number
  var [y, m, d] = ToCivil(days)
  var idx = y * 12 + (m - 1) + n
  var ny = idx >= 0 ? idx / 12 : (idx - 11) / 12
  var nm = idx - ny * 12 + 1
  return FromCivil(ny, nm, min([d, DaysInMonth(ny, nm)]))
enddef

export def ParseIso(s: string): number
  var m = matchlist(s, '\(\d\{4}\)-\(\d\{1,2}\)-\(\d\{1,2}\)')
  if empty(m)
    return NONE
  endif
  var [y, mo, d] = [str2nr(m[1]), str2nr(m[2]), str2nr(m[3])]
  if mo < 1 || mo > 12 || d < 1 || d > DaysInMonth(y, mo)
    return NONE
  endif
  return FromCivil(y, mo, d)
enddef

export def Today(): number
  var s: string = get(g:, 'planit_today', '')
  if s == ''
    s = strftime('%Y-%m-%d')
  endif
  return ParseIso(s)
enddef

export def Iso(days: number): string
  var [y, m, d] = ToCivil(days)
  return printf('%04d-%02d-%02d', y, m, d)
enddef

# 2026-12-08 Tue, the org timestamp body
export def Format(days: number): string
  return Iso(days) .. ' ' .. WDAYS[Weekday(days)]
enddef

export def Long(days: number): string
  var [y, m, d] = ToCivil(days)
  return printf('%s %d %s %d', WDAYS_LONG[Weekday(days)], d, MONTHS_LONG[m - 1], y)
enddef

export def Short(days: number): string
  var [y, m, d] = ToCivil(days)
  return printf('%s %d %s', WDAYS[Weekday(days)], d, MONTHS[m - 1])
enddef

export def MonthTitle(y: number, m: number): string
  return MONTHS_LONG[m - 1] .. ' ' .. y
enddef

export def DayName(wd: number): string
  return WDAYS[wd % 7]
enddef

export def Relative(days: number): string
  var diff = days - Today()
  if diff == 0
    return 'today'
  elseif diff == 1
    return 'tomorrow'
  elseif diff == -1
    return 'yesterday'
  elseif diff > 1 && diff < 7
    return WDAYS[Weekday(days)]
  elseif diff >= 7 && diff < 14
    return 'in ' .. diff .. 'd'
  elseif diff >= 14
    return 'in ' .. (diff / 7) .. 'w'
  elseif diff > -14
    return (-diff) .. 'd ago'
  endif
  return (-diff / 7) .. 'w ago'
enddef

# next given weekday strictly after `from`
export def NextWeekday(from: number, wd: number): number
  var delta = (wd - Weekday(from) + 7) % 7
  return from + (delta == 0 ? 7 : delta)
enddef

def MonthIndex(name: string): number
  var short = tolower(strpart(name, 0, 3))
  return index(mapnew(MONTHS, (_, v) => tolower(v)), short)
enddef

def WeekdayIndex(name: string): number
  var short = tolower(strpart(name, 0, 3))
  return index(mapnew(WDAYS, (_, v) => tolower(v)), short)
enddef

# Parse the loose date formats accepted by the date prompt:
#   today, tomorrow, yesterday, +3d, -1w, +2m, fri, next week, weekend,
#   2026-12-25, 12/25, 12/25/2027, dec 25, 25 dec
export def Parse(input: string): number
  var s = tolower(trim(input))
  var today = Today()
  if s == ''
    return NONE
  elseif s =~ '^\%(today\|tod\|now\|t\)$'
    return today
  elseif s =~ '^\%(tomorrow\|tom\|tmr\)$'
    return today + 1
  elseif s == 'yesterday'
    return today - 1
  elseif s =~ '^\%(this \)\?weekend$'
    return Weekday(today) == 6 ? today : NextWeekday(today, 6)
  elseif s == 'next week'
    return NextWeekday(today, 1)
  elseif s == 'next month'
    return AddMonths(today, 1)
  endif

  var m = matchlist(s, '^\([+-]\)\s*\(\d\+\)\s*\([dwmy]\)\?\a*$')
  if !empty(m)
    var n = str2nr(m[2]) * (m[1] == '-' ? -1 : 1)
    var unit = m[3] == '' ? 'd' : m[3]
    if unit == 'd'
      return today + n
    elseif unit == 'w'
      return today + n * 7
    elseif unit == 'm'
      return AddMonths(today, n)
    endif
    return AddMonths(today, n * 12)
  endif

  m = matchlist(s, '^\%(next \)\?\(\a\{3,}\)$')
  if !empty(m) && WeekdayIndex(m[1]) >= 0
    return NextWeekday(today, WeekdayIndex(m[1]))
  endif

  if s =~ '^\d\{4}-\d\{1,2}-\d\{1,2}$'
    return ParseIso(s)
  endif

  var ty = ToCivil(today)[0]
  m = matchlist(s, '^\(\d\{1,2}\)/\(\d\{1,2}\)\%(/\(\d\{2,4}\)\)\?$')
  if !empty(m)
    return Resolve(str2nr(m[1]), str2nr(m[2]), m[3], today, ty)
  endif

  m = matchlist(s, '^\(\a\{3,}\)\.\?\s\+\(\d\{1,2}\)\%(,\?\s\+\(\d\{4}\)\)\?$')
  if !empty(m) && MonthIndex(m[1]) >= 0
    return Resolve(MonthIndex(m[1]) + 1, str2nr(m[2]), m[3], today, ty)
  endif

  m = matchlist(s, '^\(\d\{1,2}\)\s\+\(\a\{3,}\)\.\?\%(\s\+\(\d\{4}\)\)\?$')
  if !empty(m) && MonthIndex(m[2]) >= 0
    return Resolve(MonthIndex(m[2]) + 1, str2nr(m[1]), m[3], today, ty)
  endif
  return NONE
enddef

# A month/day without a year means the next time that day comes around.
def Resolve(mo: number, d: number, year: string, today: number, ty: number): number
  var y = year == '' ? ty : str2nr(year)
  if year != '' && y < 100
    y += 2000
  endif
  if mo < 1 || mo > 12 || d < 1 || d > DaysInMonth(y, mo)
    return NONE
  endif
  var days = FromCivil(y, mo, d)
  if year == '' && days < today
    days = FromCivil(y + 1, mo, min([d, DaysInMonth(y + 1, mo)]))
  endif
  return days
enddef
