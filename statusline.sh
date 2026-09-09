#!/bin/sh
# Version: 1.4.0
# Claude Code status line: model · directory · git branch | context + plan usage bars.
#
# Receives a JSON blob describing the session on stdin. Claude Code exports the
# terminal size as COLUMNS/LINES (it captures our stdout, so tput can't see the
# terminal); segments are packed to that width and wrap onto extra rows rather
# than being clipped. Each printed line renders as its own row.
#
# Kept fork-light on purpose — it runs on every render. One jq, one date, one
# git; everything else is shell built-ins.

BAR_WIDTH=10
# Stopwatch with U+FE0F: the variation selector requests emoji presentation,
# which terminals following the Unicode width rules render as two columns.
# Bare U+23F1 is East-Asian-Neutral and renders as one, so if the icon looks
# narrow in your terminal, drop TIMER_ICON_W to 1 to keep the widths honest.
TIMER_ICON=⏱️
TIMER_ICON_W=2
DIFF_ICON=📝
DIFF_ICON_W=2
PORT_ICON=🌐
PORT_ICON_W=2
# Listening processes worth surfacing. Matched against the full command name
# with a version suffix allowed, since runtimes report themselves as python3.9,
# php8.2 and the like. Dev servers show up; Discord, AirPlay and friends do not.
PORT_CMDS='node|next-server|deno|bun|python|python3|ruby|rails|puma|unicorn|php|java|dotnet|cargo|air|uvicorn|gunicorn|daphne|vite|webpack|esbuild|http-server|serve|caddy|hugo|jekyll|rustc|elixir|beam.smp'
# How many ports to name before collapsing the rest into a +N.
PORT_MAX=4
# Rate-limit bars run at 75% of the context bar (rounded up).
RATE_BAR_WIDTH=$(( (BAR_WIDTH * 3 + 2) / 4 ))

input=$(cat)

cols=${COLUMNS:-80}
[ "$cols" -gt 0 ] 2>/dev/null || cols=80

E=$(printf '\033')
R="${E}[0m"
DIM="${E}[2m"

# jq isn't guaranteed to be on PATH in the status line's shell.
JQ=$(command -v jq 2>/dev/null) || JQ=""
[ -n "$JQ" ] || for c in /usr/bin/jq /opt/homebrew/bin/jq /usr/local/bin/jq "$HOME/opt/anaconda3/bin/jq"; do
  [ -x "$c" ] && JQ=$c && break
done

grep_str() {
  printf '%s' "$input" | grep -o "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | head -n1 | sed 's/.*:[[:space:]]*"//; s/"$//'
}

if [ -n "$JQ" ]; then
  # Percentages arrive as floats often enough (e.g. 28.000000000000004) that they
  # must be rounded here — shell arithmetic rejects a non-integer. Fields are
  # joined on US (\037) rather than tab: `read` collapses runs of tab, which
  # would silently shift every field after an empty one.
  fields=$(printf '%s' "$input" | "$JQ" -r '
    def num: if . == null then "" else (round | tostring) end;
    [ .model.display_name // ""
    , .workspace.current_dir // .cwd // ""
    , (.context_window.used_percentage | num)
    , (.context_window.total_input_tokens | num)
    , (.context_window.context_window_size | num)
    , (.rate_limits.five_hour.used_percentage | num)
    , (.rate_limits.five_hour.resets_at | num)
    , (.rate_limits.seven_day.used_percentage | num)
    , (.rate_limits.seven_day.resets_at | num)
    , (.cost.total_duration_ms | num)
    ] | join("")')
  IFS=$(printf '\037')
  read -r model dir ctx ctx_used ctx_max h5 h5_at d7 d7_at dur_ms <<EOF
$fields
EOF
  unset IFS
else
  model=$(grep_str display_name)
  dir=$(grep_str current_dir)
  ctx=""; ctx_used=""; ctx_max=""; h5=""; h5_at=""; d7=""; d7_at=""; dur_ms=""
fi

now=$(date +%s)

# Time until an epoch timestamp, as a compact "3d" / "17h" / "45m" / "<1m".
countdown() {
  at=${1%%.*}
  [ -n "$at" ] || return 0
  left=$(( at - now )) 2>/dev/null || return 0
  [ "$left" -gt 0 ] 2>/dev/null || return 0
  if [ "$left" -ge 86400 ]; then printf '%dd' $(( left / 86400 ))
  elif [ "$left" -ge 3600 ]; then printf '%dh' $(( left / 3600 ))
  elif [ "$left" -ge 60 ]; then printf '%dm' $(( left / 60 ))
  else printf '<1m'
  fi
}

# Token counts, abbreviated: 512 / 41k / 1M / 1.5M.
fmt_tokens() {
  n=${1%%.*}
  [ -n "$n" ] || return 0
  [ "$n" -ge 0 ] 2>/dev/null || return 0
  if [ "$n" -ge 1000000 ]; then
    frac=$(( (n % 1000000) / 100000 ))
    if [ "$frac" -gt 0 ]; then printf '%d.%dM' $(( n / 1000000 )) "$frac"
    else printf '%dM' $(( n / 1000000 ))
    fi
  elif [ "$n" -ge 1000 ]; then printf '%dk' $(( n / 1000 ))
  else printf '%d' "$n"
  fi
}

# Elapsed wall-clock time, compact: 45s / 12m / 2h14m / 1d3h.
fmt_duration() {
  ms=${1%%.*}
  [ -n "$ms" ] || return 0
  [ "$ms" -ge 0 ] 2>/dev/null || return 0
  secs=$(( ms / 1000 ))
  if [ "$secs" -ge 86400 ]; then printf '%dd%dh' $(( secs / 86400 )) $(( secs % 86400 / 3600 ))
  elif [ "$secs" -ge 3600 ]; then printf '%dh%dm' $(( secs / 3600 )) $(( secs % 3600 / 60 ))
  elif [ "$secs" -ge 60 ]; then printf '%dm' $(( secs / 60 ))
  else printf '%ds' "$secs"
  fi
}

# Keep the rightmost $2 columns of $1, marking the cut with an ellipsis.
trim_left() {
  s=$1 max=$2
  if [ "$max" -lt 2 ]; then OUT=''; return 0; fi
  [ "${#s}" -le "$max" ] && { OUT=$s; return 0; }
  while [ "${#s}" -gt $(( max - 1 )) ]; do s=${s#?}; done
  OUT="…$s"
}

[ -n "$dir" ] || dir=$PWD
case "$dir" in
  "$HOME") short="~" ;;
  "$HOME"/*) short="~${dir#$HOME}" ;;
  *) short="$dir" ;;
esac

branch=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)

# Uncommitted work against HEAD. --numstat is parsed rather than --shortstat
# because its columns are fixed, where --shortstat's prose drops clauses and
# switches between singular and plural. Binary files report "-" for both counts:
# they count toward the file total but contribute no lines.
files=0 added=0 removed=0
if [ -n "$branch" ]; then
  while IFS='	' read -r a r _; do
    [ -n "$a" ] || continue
    files=$(( files + 1 ))
    case "$a" in *[!0-9]*) ;; *) added=$(( added + a )) ;; esac
    case "$r" in *[!0-9]*) ;; *) removed=$(( removed + r )) ;; esac
  done <<EOF
$(git -C "$dir" diff --numstat HEAD 2>/dev/null)
EOF
fi

# Rendered here because the identity row needs its width before the path is trimmed.
# Omitted entirely when the tree is clean.
diff_seg='' diff_w=0
if [ "$files" -gt 0 ]; then
  diff_seg="${DIM}${DIFF_ICON} ${R}${files} ${E}[32m+${added}${R} ${E}[31m-${removed}${R}"
  diff_w=$(( DIFF_ICON_W + 1 + ${#files} + 1 + 1 + ${#added} + 1 + 1 + ${#removed} ))
fi

# Build one usage segment into SEG (colored) and SEGW (display columns).
# label_w is passed rather than measured: the emoji is one character but two
# columns wide, so ${#label} would under-count it.
build_usage() {
  label=$1 label_w=$2 pct=${3%%.*} width=$4 resets=$5 extra=$6
  SEG='' SEGW=0
  [ -n "$pct" ] || return 0
  [ "$pct" -ge 0 ] 2>/dev/null || return 0

  if [ "$pct" -ge 85 ]; then color="${E}[31m"          # red
  elif [ "$pct" -ge 60 ]; then color="${E}[38;5;208m"  # orange
  elif [ "$pct" -ge 35 ]; then color="${E}[33m"        # yellow
  else color="${E}[32m"                                # green
  fi

  filled=$(( (pct * width + 50) / 100 ))
  [ "$filled" -lt 1 ] && [ "$pct" -gt 0 ] && filled=1
  [ "$filled" -gt "$width" ] && filled=$width

  # Braces are required: bash would otherwise read the leading UTF-8 byte of
  # the block character as part of the variable name.
  bar=''
  i=0
  while [ "$i" -lt "$filled" ]; do bar="${bar}█"; i=$((i + 1)); done
  rest=''
  while [ "$i" -lt "$width" ]; do rest="${rest}░"; i=$((i + 1)); done

  SEG="${DIM}${label}${R}${color}${bar}${R}${E}[2;37m${rest}${R} ${color}${pct}%${R}"
  SEGW=$(( label_w + width + 1 + ${#pct} + 1 ))

  if [ -n "$extra" ]; then
    SEG="${SEG} ${DIM}${extra}${R}"
    SEGW=$(( SEGW + 1 + ${#extra} ))
  fi

  until=$(countdown "$resets")
  if [ -n "$until" ]; then
    SEG="${SEG}${DIM}·${until}${R}"
    SEGW=$(( SEGW + 1 + ${#until} ))
  fi
}

# --- identity: model, directory, branch, diffstat ------------------------------------

# Widths of everything but the path, including each item's leading space and
# the brackets around the branch.
ident_w=0
[ -n "$model" ] && ident_w=$(( ident_w + ${#model} ))
[ -n "$branch" ] && ident_w=$(( ident_w + 3 + ${#branch} ))
[ -n "$diff_seg" ] && ident_w=$(( ident_w + 1 + diff_w ))

# Folder icon (2 columns) plus its trailing space, and a leading space when
# the model precedes it.
dir_pad=3
[ -n "$model" ] && dir_pad=$(( dir_pad + 1 ))

# The path yields first when the identity alone can't fit.
trim_left "$short" $(( cols - ident_w - dir_pad ))
short=$OUT

ident=''
[ -n "$model" ] && ident="${E}[94m${model}${R}"
if [ -n "$short" ]; then
  [ -n "$ident" ] && ident="${ident} "
  ident="${ident}📁 ${E}[36m${short}${R}"
  ident_w=$(( ident_w + dir_pad + ${#short} ))
fi
[ -n "$branch" ] && ident="${ident} ${E}[33m[${branch}]${R}"
[ -n "$diff_seg" ] && ident="${ident} ${diff_seg}"

# --- listening dev servers --------------------------------------------------

# Anything a dev runtime is listening on, whoever started it. Deliberately not
# limited to this session's children: a server left over from an earlier session
# is reparented to init, and that orphan is exactly the one worth remembering.
port_seg='' port_w=0
if command -v lsof >/dev/null 2>&1; then
  ports=$(lsof -nP +c 0 -iTCP -sTCP:LISTEN 2>/dev/null \
    | awk -v re="^($PORT_CMDS)[0-9._-]*$" 'NR > 1 && $1 ~ re { n = split($9, a, ":"); print a[n] }' \
    | sort -un)
  if [ -n "$ports" ]; then
    shown='' count=0 extra=0
    for prt in $ports; do
      count=$(( count + 1 ))
      if [ "$count" -le "$PORT_MAX" ]; then
        shown="${shown}${shown:+ }${prt}"
      else
        extra=$(( extra + 1 ))
      fi
    done
    [ "$extra" -gt 0 ] && shown="${shown} +${extra}"
    port_seg="${DIM}${PORT_ICON} ${R}${E}[36m${shown}${R}"
    port_w=$(( PORT_ICON_W + 1 + ${#shown} ))
  fi
fi

# --- usage segments ---------------------------------------------------------

ctx_of=''
[ -n "$ctx_used" ] && [ -n "$ctx_max" ] &&
  ctx_of="($(fmt_tokens "$ctx_used")/$(fmt_tokens "$ctx_max"))"

build_usage '🧠 ' 3 "$ctx" "$BAR_WIDTH" '' "$ctx_of"; ctx_seg=$SEG ctx_w=$SEGW
build_usage '5h ' 3 "$h5" "$RATE_BAR_WIDTH" "$h5_at" ''; h5_seg=$SEG h5_w=$SEGW
build_usage 'wk ' 3 "$d7" "$RATE_BAR_WIDTH" "$d7_at" ''; d7_seg=$SEG d7_w=$SEGW

# Session wall-clock time. Not a percentage, so it is built directly rather
# than through build_usage. Icon width comes from TIMER_ICON_W rather than
# ${#TIMER_ICON}, which counts characters, not display columns.
elapsed=$(fmt_duration "$dur_ms")
time_seg='' time_w=0
if [ -n "$elapsed" ]; then
  time_seg="${DIM}${TIMER_ICON} ${R}${elapsed}"
  time_w=$(( TIMER_ICON_W + 1 + ${#elapsed} ))
fi

# --- pack segments into rows ------------------------------------------------

line=$ident
line_w=$ident_w
after_ident=1

# Append a segment to the current row, or start a new row when it won't fit.
place() {
  seg=$1 w=$2
  [ -n "$seg" ] || return 0

  # $3 forces a separator; otherwise "|" divides the groups and "-" divides
  # segments within one.
  if [ -n "$3" ]; then sep="${DIM}$3${R}"
  elif [ "$after_ident" = 1 ]; then sep="${DIM}|${R}"
  else sep="${DIM}-${R}"
  fi

  if [ "$line_w" -eq 0 ]; then
    line=$seg; line_w=$w
  elif [ $(( line_w + 3 + w )) -le "$cols" ]; then
    line="${line} ${sep} ${seg}"; line_w=$(( line_w + 3 + w ))
  else
    printf '%s\n' "$line"
    line=$seg; line_w=$w
  fi
  after_ident=0
}

place "$ctx_seg" "$ctx_w"
place "$h5_seg" "$h5_w"
place "$d7_seg" "$d7_w"
place "$time_seg" "$time_w"
place "$port_seg" "$port_w" "|"

[ -n "$line" ] && printf '%s\n' "$line"
