# claude-statusline

A status line for [Claude Code](https://claude.com/claude-code) showing the working
directory, git branch, active model, context window usage, and your plan's rate
limits — with progress bars that recolor as they fill and reflow onto extra rows
when the terminal is too narrow.

```
Opus 5 📁 ~/projects/api [main] 📝 3 +42 -8 | 🧠 ███░░░░░░░ 28% (284k/1M) - 5h ██░░░░░░ 24%·2h - wk █████░░░ 61%·3d - ⏱️ 2h14m | 🌐 3000 5173
```

## What it shows

| Segment | Meaning |
|---|---|
| `Opus 5` | Active model — updates live when you switch with `/model` |
| `📁 ~/projects/api` | Current directory, `$HOME` collapsed to `~` |
| `[main]` | Git branch, when inside a repo |
| `📝 3 +42 -8` | Uncommitted files changed, lines added, lines removed |
| `🧠 … 28% (284k/1M)` | Context window used, with token counts against the model's window |
| `5h … 24%·2h` | Rolling 5-hour rate limit, and time until it resets |
| `wk … 61%·3d` | Rolling 7-day rate limit, and time until it resets |
| `⏱️ 2h14m` | Wall-clock time since the session started |
| `🌐 3000 5173` | Ports a dev server is listening on, whoever started it |

The `|` divides three groups — where you are, session usage, what is running.
Bars and percentages share a fill-based color: green under 35%, yellow to 59%,
orange to 84%, red at 85%+.

## Install

```sh
curl -o ~/.claude/statusline.sh \
  https://raw.githubusercontent.com/Huynha1/claude-statusline/main/statusline.sh
chmod +x ~/.claude/statusline.sh
```

Then add the `statusLine` block from `settings.snippet.json` to `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.claude/statusline.sh"
  }
}
```

It appears on the next render. Requires `jq` — already at `/usr/bin/jq` on
current macOS; `apt install jq` or `brew install jq` otherwise. Without it the
script degrades to showing just the directory and model rather than failing.

## Responsive layout

Claude Code captures the script's stdout, so `tput cols` cannot see the terminal.
It instead exports the real dimensions as `COLUMNS`/`LINES` (Claude Code v2.1.153+),
which this script reads to pack segments to the available width. Anything that
does not fit moves to its own row instead of being clipped:

```
# 70 columns
Opus 5 📁 ~/projects/api [main] 📝 3 +42 -8 | 🧠 ███░░░░░░░ 28% (284k/1M)
5h ██░░░░░░ 24%·2h - wk █████░░░ 61%·3d - ⏱️ 2h14m
```

A very long path is truncated from the left with an ellipsis so the branch and
model always stay visible. Because the script re-runs on every render, resizing
the terminal is picked up automatically — there is no polling or resize hook.

## Customizing

`BAR_WIDTH` at the top of the script sets the context bar length. The rate-limit
bars derive from it at 75%, so changing the one value rescales everything:

```sh
BAR_WIDTH=10
RATE_BAR_WIDTH=$(( (BAR_WIDTH * 3 + 2) / 4 ))
```

Color thresholds live in `build_usage`; the segment order is the `place`
calls at the bottom of the file.

`DIFF_ICON` / `DIFF_ICON_W` do the same for the diffstat glyph, and
`PORT_ICON` / `PORT_ICON_W` for the listening-ports glyph.

`PORT_CMDS` is the list of process names that count as a dev server, matched
with a version suffix allowed so `python3.9` and `php8.2` are caught. `PORT_MAX`
is how many ports get named before the rest collapse into a `+N`.

`TIMER_ICON` / `TIMER_ICON_W` set the session-timer glyph and how many columns
it occupies. The default `⏱️` is `U+23F1 U+FE0F` — the variation selector
requests emoji presentation, which terminals following the Unicode width rules
render as two columns. Bare `U+23F1` is East-Asian-Neutral and renders as one,
so if the icon looks narrow, drop `TIMER_ICON_W` to `1`.

## Implementation notes

Three things that are easy to get wrong here, kept as comments in the source:

- **Percentages arrive as floats.** `used_percentage` can be `28.000000000000004`.
  Shell arithmetic rejects a non-integer, which silently makes the whole segment
  vanish — so jq rounds every numeric field before the shell sees it.
- **Fields are joined on `\037`, not tab.** `read` treats tab as IFS whitespace and
  collapses runs of it, so a single empty field would shift every value after it.
- **`"${bar}█"`, never `"$bar█"`.** Bash reads the leading UTF-8 byte of the block
  character as part of the variable name, producing corrupt single-byte bars.

The script runs on every render, so it is kept fork-light: one `jq`, one `git`,
one `date`, and shell built-ins for everything else.

## License

MIT

## Listening dev servers

The `🌐` section lists ports that a dev runtime is listening on — a forgotten
`npm run dev` from three sessions ago shows up just as plainly as one you started
a minute ago.

It deliberately does **not** limit itself to processes this session started. A
server outliving the session that launched it gets reparented to init, so
filtering by ancestry would hide exactly the orphan worth remembering.

The scan is one `lsof` call and costs roughly 20 ms of the render's ~75 ms. To
turn it off, set `PORT_CMDS` to a name nothing matches.

## Releases

Tagged versions are published as [GitHub Releases](https://github.com/Huynha1/claude-statusline/releases),
each with `statusline.sh` attached. To install a specific version:

```sh
curl -Lo ~/.claude/statusline.sh \
  https://github.com/Huynha1/claude-statusline/releases/latest/download/statusline.sh
chmod +x ~/.claude/statusline.sh
```

Releases are cut automatically by `.github/workflows/release.yml` when a version
tag is pushed. The workflow checks the script's syntax and verifies the tag
matches the `# Version:` line in `statusline.sh`, so bump that first:

```sh
git tag -a v1.1.0 -m "Describe the change"
git push origin v1.1.0
```

See [CHANGELOG.md](CHANGELOG.md) for the history.
