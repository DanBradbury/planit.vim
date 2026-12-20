vim9script
import autoload 'planit/actions.vim'

def Buf(lines: list<string>): number
  enew!
  setline(1, lines)
  return bufnr()
enddef

def g:Test_toggle_adds_and_removes_closed()
  var b = Buf(['* Tasks', '** TODO Write', 'body'])
  actions.Toggle(b, 2)
  assert_equal('** DONE Write', getline(2))
  assert_match('^   CLOSED: \[2026-12-08 Tue \d\d:\d\d\]$', getline(3))
  actions.Toggle(b, 2)
  assert_equal(['* Tasks', '** TODO Write', 'body'], getline(1, '$'))
enddef

def g:Test_dates_share_one_planning_line()
  var b = Buf(['** TODO Write', 'body'])
  actions.SetDate(b, 1, 'deadline', 20800)
  actions.SetDate(b, 1, 'scheduled', 20795)
  assert_equal('   SCHEDULED: <2026-12-08 Tue> DEADLINE: <2026-12-13 Sun>', getline(2))
  actions.SetDate(b, 1, 'scheduled', -999999)
  actions.SetDate(b, 1, 'deadline', -999999)
  assert_equal(['** TODO Write', 'body'], getline(1, '$'))
enddef

def g:Test_add_heading_positions()
  var b = Buf(['* A', '** TODO one', '   - [ ] x', '', '* B'])
  assert_equal(4, actions.AddHeading(b, 2, 'sibling', 'two', 'TODO'))
  assert_equal('** TODO two', getline(4))
  assert_equal(5, actions.AddHeading(b, 4, 'child', 'deep'))
  assert_equal('*** deep', getline(5))
  var l = actions.AddHeading(b, 0, 'top', 'C')
  assert_equal(['', '* C'], getline(l - 1, l))
  var e = Buf([''])
  assert_equal(1, actions.AddHeading(e, 0, 'top', 'First'))
  assert_equal(['* First'], getline(1, '$'))
enddef

def g:Test_checklist_items()
  var b = Buf(['* A', '  intro', '** child'])
  assert_equal(3, actions.AddCheckbox(b, 1, 'first'))
  assert_equal('  - [ ] first', getline(3))
  assert_equal(4, actions.AddCheckbox(b, 3, 'second'))
  actions.ToggleCheckbox(b, 4)
  assert_equal('  - [x] second', getline(4))
  assert_equal(5, actions.CheckboxToTask(b, 3))
  assert_equal(['* A', '  intro', '  - [x] second', '** child', '** TODO first'], getline(1, '$'))
enddef

def g:Test_move_shift_refile()
  var b = Buf(['* A', '** one', '*** sub', '** two', '* B'])
  assert_equal(3, actions.Move(b, 2, 1))
  assert_equal(['* A', '** two', '** one', '*** sub', '* B'], getline(1, '$'))
  assert_equal(2, actions.Move(b, 3, -1))
  assert_equal(0, actions.Move(b, 2, -1))
  assert_true(actions.Shift(b, 2, 1))
  assert_equal(['*** one', '**** sub'], getline(2, 3))
  assert_false(actions.Shift(b, 1, -1))
  actions.Shift(b, 2, -1)
  assert_true(actions.Refile(b, 2, b, 5))
  assert_equal(['* A', '** two', '* B', '** one', '*** sub'], getline(1, '$'))
  assert_false(actions.Refile(b, 3, b, 4))
enddef

def g:Test_subtree_delete()
  var b = Buf(['* A', '** one', 'text', '** two'])
  actions.DeleteSubtree(b, 2)
  assert_equal(['* A', '** two'], getline(1, '$'))
enddef

import autoload 'planit/menu.vim'

def g:Test_heading_link_jumps()
  enew!
  setline(1, ['* Launch', '** TODO Write', 'see [[*Write][the task]] or https://example.com/x'])
  cursor(3, 8)
  assert_equal('*Write', menu.LinkUnderCursor())
  cursor(3, 33)
  assert_equal('https://example.com/x', menu.LinkUnderCursor())
  cursor(3, 1)
  assert_equal('', menu.LinkUnderCursor())
  menu.OpenLink('*Write')
  assert_equal(2, line('.'))
enddef
