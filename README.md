# planit.vim

Org-style planning for Vim 9, rewritten in Vim9 script from
[vim-plan](https://github.com/DanBradbury/vim-plan). Plain `*.plan` text files, drawn nicely, driven
from one key: **Enter**.

![](doc/screenshot.png)

```
◉ Launch planit.vim                                  :vim:  ━━━━━━──── 3/5
 ◐ DOING [#A] Rewrite the core in vim9 script       :code:   2/3   ⚑ due Thu   ◷ today
   SCHEDULED: <2026-12-08 Tue> DEADLINE: <2026-12-10 Thu>
   ☑ parser
   ☑ date math
   ☐ popup widgets
 ○ TODO Write the help file                          :docs:  ⚑ overdue 4d
 ✔ DONE Pick a name
```

## No hotkeys to learn

Press **Enter** anywhere in a plan file and pick from a menu. Menus change
with the line: on a task you can mark it done, schedule it, set a deadline,
priority or tags, add subtasks and checklist items, move or refile it. On a
checklist item you can check it off or turn it into a task. On a link Enter
just opens it.

Every popup works the same: arrows to move, Enter to choose, Esc to go back,
type to filter. Dates come from a quick menu (today, tomorrow, this weekend,
next week…), a month calendar, or loose text like `fri`, `+3d`, `dec 25`.

## Dashboard

`:Planit` shows overdue tasks, today, the next 7 days, every open task grouped
by file, and what you finished this week, across all your plan files. Enter
on a task to act on it without leaving the dashboard; the button row creates
tasks, searches, filters by tag and opens today's note.

```
  ◉ planit                                             Tuesday 8 December 2026
  ─────────────────────────────────────────────────────────────────────────────
  7 open   3 today   1 overdue   4 done this week

   + New task    ⌕ Search    ⚑ Filter    ★ Today    ✎ Files    ↻ Refresh

  ▾ ▲ Overdue  1
      ○ TODO  Write the help file  #docs      example › Launch     ⚑ overdue 4d
  ▾ ★ Today  2
      ○ TODO  Buy milk                          inbox › Inbox          ◷ today
      ◐ DOING A Rewrite the core in vim9        example › Launch     ⚑ due Thu
```

## Also

- `:PlanitToday` daily notes that offer to carry over unfinished tasks
- `:PlanitCapture` quick capture into an inbox
- `:PlanitSearch` fuzzy search across every task
- folding by heading, list continuation in insert mode
- reads files from the original plugin as-is (`TODO:`, `NEIN`, `~/.plan_registry`)

## Install

Needs Vim 9.0+ (9.0.1000+ for the inline progress/due decorations).

```vim
" vim-plug
Plug 'DanBradbury/planit.vim'
" Vundle
Plugin 'DanBradbury/planit.vim'
```

or use Vim's packages: `git clone https://github.com/DanBradbury/planit.vim ~/.vim/pack/plugins/start/planit.vim`.
Don't load it alongside the original plugin; both claim `*.plan`.

Plans live in `~/planit` by default (`g:planit_home`). See `:help planit`.

## Tests

```sh
./test/run.sh
```
