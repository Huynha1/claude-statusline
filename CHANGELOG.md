# Changelog

All notable changes to this project are documented here.
This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.4.0] - 2026-09-09

### Added
- Listening dev servers (`🌐 3000 5173`) — ports held by a dev runtime, sorted
  numerically, collapsing to `+N` past `PORT_MAX`.
- `PORT_ICON` / `PORT_ICON_W` / `PORT_CMDS` / `PORT_MAX` constants.
- `place` takes an optional third argument to force a segment's separator.

### Changed
- The ports section is divided from the session telemetry with `|` rather than
  `-`, so the line reads as three groups: where you are, session usage, what is
  running.

### Notes
- Ports are not filtered to this session's descendants on purpose. A server that
  outlives the session that started it is reparented to init, so an ancestry
  filter would hide the orphan that most deserves surfacing.
- Command names are matched with a trailing version suffix allowed — runtimes
  report themselves as `python3.9` or `php8.2`, and an exact match silently
  missed them.
- The scan adds roughly 20 ms to a render that otherwise costs about 55 ms.

## [1.3.0] - 2026-08-25

### Added
- Working-tree diffstat (`📝 3 +5 -1`) — uncommitted files changed, lines added,
  lines removed — placed directly after the branch, so everything identifying
  *where you are* sits before the `|` and the telemetry after it.
- `DIFF_ICON` / `DIFF_ICON_W` constants matching the timer's.

### Notes
- The diffstat comes from `git diff --numstat HEAD` rather than the payload's
  `total_lines_added` / `total_lines_removed`, which carry no file count. That
  makes the three numbers self-consistent, and scoped to the working tree rather
  than to the session.
- `--numstat` is parsed instead of `--shortstat`: its columns are fixed, where
  shortstat's prose drops clauses and switches between singular and plural.
  Binary files count toward the file total and contribute no lines, matching git.
- The segment is built before the path is trimmed, since the identity row needs
  its width in the budget — otherwise the path would claim room the diffstat
  then needed and the row would overflow.
- Omitted entirely when the tree is clean or the directory is not a repository.

## [1.2.0] - 2026-08-25

### Added
- Session timer segment (`⏱️ 2h14m`) showing wall-clock time since the session
  started, read from `cost.total_duration_ms`. Scales its own format across
  `45s` / `12m` / `2h14m` / `2d3h`.
- `TIMER_ICON` and `TIMER_ICON_W` constants for the timer glyph and its column
  width. The default is `U+23F1 U+FE0F`; the variation selector is what makes it
  two columns wide, since bare `U+23F1` is East-Asian-Neutral and renders as one.

The timer omits itself entirely when `cost` is absent from the payload, and
wraps through the same packing logic as every other segment.

## [1.1.0] - 2026-08-25

### Changed
- Reordered the identity segment to lead with the model: `Opus 5 📁 ~/path [main]`.
- Dropped the brackets around the model name and put them around the git branch.
- Added a 📁 icon before the directory.

Width accounting was updated to match — the folder icon is one character but two
terminal columns, so it is counted rather than measured, and path truncation
still keeps the model and branch visible at narrow widths.

## [1.0.0] - 2026-08-25

Initial release.

### Added
- Status line showing directory, git branch, and active model.
- Context window bar with used percentage and token counts against the model's
  window (`🧠 ███░░░░░░░ 28% (284k/1M)`), read from the session payload so it
  follows the current model rather than assuming a fixed size.
- Rolling 5-hour and 7-day plan rate-limit bars, each with a countdown to its
  reset time.
- Fill-based coloring shared by every bar and percentage: green under 35%,
  yellow to 59%, orange to 84%, red at 85%+.
- Responsive layout — segments are packed to `$COLUMNS` and wrap onto extra rows
  instead of being clipped; long paths truncate from the left so the branch and
  model stay visible.
- Graceful degradation when `jq` is unavailable, and when `rate_limits` or
  individual fields are missing from the payload.

[1.4.0]: https://github.com/Huynha1/claude-statusline/releases/tag/v1.4.0
[1.3.0]: https://github.com/Huynha1/claude-statusline/releases/tag/v1.3.0
[1.2.0]: https://github.com/Huynha1/claude-statusline/releases/tag/v1.2.0
[1.1.0]: https://github.com/Huynha1/claude-statusline/releases/tag/v1.1.0
[1.0.0]: https://github.com/Huynha1/claude-statusline/releases/tag/v1.0.0
