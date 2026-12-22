# Rex config

My config for the [Rex](https://www.superlogical.com/rex/docs) terminal multiplexer.

## Install

```sh
git clone git@github.com:noj/rex-config.git ~/.config/rex
rex config check && rex config reload
```

Run `rex config reload` after each change. `rex keymap` lists every binding.

## Keys

The prefix is `ctrl+b`.

| Key | Action |
|---|---|
| `t` | Go to a worktree's tab, or open it with Claude and a shell. "New branch…" creates one |
| `r` | Pick an open PR and review it in its own tab |
| `d` | Review uncommitted changes in a full-tab nvim |
| `e` | Open nvim beside the pane, in the same directory |
| `a` / `g` | View activity / go to anything |
| `w` | Switch session |
| `c`, `n` / `p` | New tab, next / previous tab |
| `v` / `-` | Split right / down |
| `h` `j` `k` `l` | Focus the pane in that direction |
| `z` | Zoom the pane |

Most of the tab and pane keys also work as `ctrl+alt+<key>`; see `init.lua`.

## Requirements

- `a` and `g` need Settings > Developer > Experimental Features > New Quick Switcher.
- `t` and `r` expect the main checkout in `~/work/endra`.
- `r` needs `gh` in `/opt/homebrew/bin`, and the `rvw` shell function.
- "New branch…" needs the `wtn` shell function.
- `d` needs diffview.nvim.

`wtn` and `rvw` are in my `~/.zshrc`. They call `endra-worktree` and `review`.
