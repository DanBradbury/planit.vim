vim9script
import autoload 'planit/parse.vim'

def g:Test_headline_fields()
  var h = parse.ParseHeadline('** TODO [#A] Write the intro  :docs:work:')
  assert_equal(2, h.level)
  assert_equal('TODO', h.state)
  assert_equal('A', h.priority)
  assert_equal('Write the intro', h.title)
  assert_equal(['docs', 'work'], h.tags)
  assert_equal('** TODO [#A] Write the intro  :docs:work:', parse.FormatHeadline(h))
enddef

def g:Test_aligned_tags_keep_their_column()
  var text = '** TODO Write the help file          :docs:'
  var h = parse.ParseHeadline(text)
  assert_equal('Write the help file', h.title)
  h.state = 'DONE'
  assert_equal('** DONE Write the help file          :docs:', parse.FormatHeadline(h))
  h.title = 'A much longer title that runs past the tag column'
  assert_equal('** DONE A much longer title that runs past the tag column :docs:', parse.FormatHeadline(h))
enddef

def g:Test_headline_plain_and_legacy()
  var h = parse.ParseHeadline('* Tasks')
  assert_equal({level: 1, state: '', priority: '', title: 'Tasks', tags: []}, h)
  # the original plugin wrote a colon after the keyword
  h = parse.ParseHeadline('** TODO: mimic the org tutorial')
  assert_equal('TODO', h.state)
  assert_equal('mimic the org tutorial', h.title)
  assert_equal('NEIN', parse.ParseHeadline('** NEIN: thing').state)
  # unknown upper case words are part of the title
  assert_equal('API cleanup', parse.ParseHeadline('** API cleanup').title)
  assert_equal({}, parse.ParseHeadline('*bold* text'))
  assert_equal({}, parse.ParseHeadline('   ** indented'))
enddef

def g:Test_planning_round_trip()
  var p = parse.ParsePlanning('   SCHEDULED: <2026-12-08 Tue> DEADLINE: <2026-12-10 Thu>')
  assert_equal({scheduled: '<2026-12-08 Tue>', deadline: '<2026-12-10 Thu>'}, p)
  assert_equal('   SCHEDULED: <2026-12-08 Tue> DEADLINE: <2026-12-10 Thu>', parse.FormatPlanning(p, '   '))
  p = parse.ParsePlanning('   CLOSED: [2024-12-14 Sat 08:40AM]')
  assert_equal('[2024-12-14 Sat 08:40AM]', p.closed)
  assert_equal(20071, parse.StampDays(p.closed))
  assert_equal({}, parse.ParsePlanning('just text'))
enddef

def g:Test_checkboxes()
  assert_equal({indent: '   ', bullet: '-', mark: ' ', text: 'subtask'}, parse.ParseCheckbox('   - [ ] subtask'))
  assert_equal('x', parse.ParseCheckbox('- [X] done').mark)
  assert_equal('*', parse.ParseCheckbox('  * [>] moved').bullet)
  assert_equal('1.', parse.ParseCheckbox('1. [-] nope').bullet)
  assert_equal({}, parse.ParseCheckbox('* [ ] col zero star is a heading'))
  assert_equal({}, parse.ParseCheckbox('- plain'))
  assert_equal('plain', parse.ParseBullet('  - plain').text)
enddef

def g:Test_parse_lines_structure()
  var lines = [
    '* Project',
    '** TODO Write',
    '   SCHEDULED: <2026-12-09 Wed>',
    '   - [x] outline',
    '   - [ ] draft',
    '*** DONE Sub',
    '** DONE Ship',
    '* Other',
  ]
  var heads = parse.ParseLines(lines)
  assert_equal(5, len(heads))
  var [project, write, sub, ship, other] = heads
  assert_equal(7, project.end)
  assert_equal(2, project.total_children)
  assert_equal(1, project.done_children)
  assert_equal('<2026-12-09 Wed>', write.scheduled)
  assert_equal(2, write.total_boxes)
  assert_equal(1, write.done_boxes)
  assert_equal(1, write.total_children)
  assert_equal(['Project', 'Write'], sub.path)
  assert_equal(6, write.end)
  assert_equal(-1, other.parent)
  assert_equal(8, other.end)
enddef
