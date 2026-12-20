vim9script
import autoload 'planit/date.vim'

def g:Test_civil_round_trip()
  assert_equal(0, date.FromCivil(1970, 1, 1))
  assert_equal(20430, date.FromCivil(2025, 12, 8))
  for d in [-1000, -1, 0, 59, 11016, 20795, 40000]
    var [y, m, dd] = date.ToCivil(d)
    assert_equal(d, date.FromCivil(y, m, dd))
  endfor
  assert_equal([2024, 2, 29], date.ToCivil(date.FromCivil(2024, 2, 29)))
enddef

def g:Test_weekday_and_format()
  var d = date.FromCivil(2026, 12, 8)
  assert_equal(2, date.Weekday(d))
  assert_equal('2026-12-08 Tue', date.Format(d))
  assert_equal('Tuesday 8 December 2026', date.Long(d))
  assert_equal(1, date.Weekday(-3))
enddef

def g:Test_add_months_clamps()
  var jan31 = date.FromCivil(2026, 1, 31)
  assert_equal('2026-02-28', date.Iso(date.AddMonths(jan31, 1)))
  assert_equal('2025-12-31', date.Iso(date.AddMonths(jan31, -1)))
  assert_equal('2027-01-31', date.Iso(date.AddMonths(jan31, 12)))
enddef

def g:Test_parse_loose_dates()
  var today = date.Today()
  assert_equal('2026-12-08', date.Iso(today))
  assert_equal(today, date.Parse('today'))
  assert_equal(today + 1, date.Parse('tomorrow'))
  assert_equal(today + 3, date.Parse('+3d'))
  assert_equal(today + 3, date.Parse('+3'))
  assert_equal(today + 14, date.Parse('+2w'))
  assert_equal('2027-01-08', date.Iso(date.Parse('+1m')))
  assert_equal('2026-12-11', date.Iso(date.Parse('fri')))
  assert_equal('2026-12-15', date.Iso(date.Parse('tue')))
  assert_equal('2026-12-14', date.Iso(date.Parse('next week')))
  assert_equal('2026-12-12', date.Iso(date.Parse('weekend')))
  assert_equal('2026-12-25', date.Iso(date.Parse('12/25')))
  assert_equal('2027-03-01', date.Iso(date.Parse('3/1')))
  assert_equal('2027-12-25', date.Iso(date.Parse('12/25/2027')))
  assert_equal('2026-12-25', date.Iso(date.Parse('dec 25')))
  assert_equal('2026-12-25', date.Iso(date.Parse('25 December')))
  assert_equal('2027-01-02', date.Iso(date.Parse('2027-01-02')))
  assert_equal(date.NONE, date.Parse('banana'))
  assert_equal(date.NONE, date.Parse('2/30'))
enddef

def g:Test_relative()
  var today = date.Today()
  assert_equal('today', date.Relative(today))
  assert_equal('tomorrow', date.Relative(today + 1))
  assert_equal('Fri', date.Relative(today + 3))
  assert_equal('in 10d', date.Relative(today + 10))
  assert_equal('3d ago', date.Relative(today - 3))
enddef
