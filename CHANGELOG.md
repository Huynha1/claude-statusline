# Changelog

All notable changes to this project are documented here.
This project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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

[1.0.0]: https://github.com/Huynha1/claude-statusline/releases/tag/v1.0.0
