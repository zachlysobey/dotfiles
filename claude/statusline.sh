#!/bin/bash
# Claude Code statusline: PS1-derived prompt with PR tracking + session stats
set -euo pipefail

INPUT=$(cat)
CACHE_DIR="/tmp/claude-statusline-cache"
mkdir -p "$CACHE_DIR"

# ── Extract JSON fields ──────────────────────────────────────────────
MODEL=$(echo "$INPUT" | jq -r '.model.display_name // "?"')
CWD=$(echo "$INPUT" | jq -r '.workspace.current_dir // .cwd // "."')
PCT=$(echo "$INPUT" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
COST=$(echo "$INPUT" | jq -r '.cost.total_cost_usd // 0')
DURATION_MS=$(echo "$INPUT" | jq -r '.cost.total_duration_ms // 0')
LINES_ADDED=$(echo "$INPUT" | jq -r '.cost.total_lines_added // 0')
LINES_REMOVED=$(echo "$INPUT" | jq -r '.cost.total_lines_removed // 0')
TOTAL_IN=$(echo "$INPUT" | jq -r '.context_window.total_input_tokens // 0')
TOTAL_OUT=$(echo "$INPUT" | jq -r '.context_window.total_output_tokens // 0')
CACHE_READ=$(echo "$INPUT" | jq -r '.context_window.current_usage.cache_read_input_tokens // 0')
CACHE_CREATE=$(echo "$INPUT" | jq -r '.context_window.current_usage.cache_creation_input_tokens // 0')

# ── ANSI colors (real bytes via $'...' so they mix safely with OSC 8) ─
RST=$'\033[0m'
BOLD=$'\033[1m'
DIM=$'\033[2m'
BLUE=$'\033[34m'
GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[31m'
CYAN=$'\033[36m'
MAGENTA=$'\033[35m'

# ── PS1-derived: dir + branch ────────────────────────────────────────
DIR_NAME=$(basename "$CWD")
PARENT_NAME=$(basename "$(dirname "$CWD")")
SHORT_PATH="${PARENT_NAME}/${DIR_NAME}"

BRANCH=""
if git -C "$CWD" rev-parse --git-dir &>/dev/null; then
    BRANCH=$(git -C "$CWD" branch --show-current 2>/dev/null || echo "")
fi

# ── Current branch's PR (cached for 60s) ─────────────────────────────
PR_DISPLAY=""
if [[ -n "$BRANCH" ]]; then
    PR_CACHE="$CACHE_DIR/pr_$(echo "$CWD/$BRANCH" | tr '/' '_')"
    PR_CACHE_AGE=$(( $(date +%s) - $(stat -f %m "$PR_CACHE" 2>/dev/null || echo 0) ))

    if [[ "$PR_CACHE_AGE" -ge 60 ]]; then
        (cd "$CWD" && gh pr view --json number,url,mergeable,mergeStateStatus \
            --jq '[.number, .url, .mergeable, .mergeStateStatus] | @tsv') > "$PR_CACHE" 2>/dev/null || true
    fi

    IFS=$'\t' read -r PR_NUM PR_URL PR_MERGEABLE PR_STATE < "$PR_CACHE" || true

    if [[ -n "$PR_NUM" ]]; then
        case "$PR_MERGEABLE/$PR_STATE" in
            CONFLICTING/*|*/DIRTY)            PR_COLOR="$RED" ;;
            */BEHIND)                         PR_COLOR="$YELLOW" ;;
            */BLOCKED)                        PR_COLOR="$MAGENTA" ;;
            */CLEAN|*/HAS_HOOKS|*/UNSTABLE)   PR_COLOR="$GREEN" ;;
            *)                                PR_COLOR="$DIM" ;;
        esac
        # OSC 8 hyperlink: ESC ] 8 ; ; URL ST  TEXT  ESC ] 8 ; ; ST
        PR_LINK=$'\033]8;;'"${PR_URL}"$'\033\\'"${PR_COLOR}#${PR_NUM}${RST}"$'\033]8;;\033\\'
        PR_DISPLAY=" ${DIM}(${RST}${PR_LINK}${DIM})${RST}"
    fi
fi

# ── LINE 1: PS1-derived prompt ───────────────────────────────────────
LINE1="${BLUE}${SHORT_PATH}${RST}"
if [[ -n "$BRANCH" ]]; then
    LINE1="${LINE1} ${GREEN}${BRANCH}${RST}"
fi
LINE1="${LINE1}${PR_DISPLAY}"

printf '%s\n' "$LINE1"

# ── LINE 2: Model + context bar + stats ──────────────────────────────

# Context bar with color
if [[ "$PCT" -ge 90 ]]; then BAR_COLOR="$RED"
elif [[ "$PCT" -ge 70 ]]; then BAR_COLOR="$YELLOW"
else BAR_COLOR="$GREEN"; fi

BAR_WIDTH=15
FILLED=$((PCT * BAR_WIDTH / 100))
EMPTY=$((BAR_WIDTH - FILLED))
BAR=""
[[ "$FILLED" -gt 0 ]] && BAR=$(printf "%${FILLED}s" | tr ' ' '▓')
[[ "$EMPTY" -gt 0 ]] && BAR="${BAR}$(printf "%${EMPTY}s" | tr ' ' '░')"

# Format cost
COST_FMT=$(printf '$%.2f' "$COST")

# Format duration
DURATION_SEC=$((DURATION_MS / 1000))
MINS=$((DURATION_SEC / 60))
SECS=$((DURATION_SEC % 60))
if [[ $MINS -gt 0 ]]; then
    TIME_FMT="${MINS}m${SECS}s"
else
    TIME_FMT="${SECS}s"
fi

# Lines changed
CHANGES=""
if [[ "$LINES_ADDED" -gt 0 || "$LINES_REMOVED" -gt 0 ]]; then
    CHANGES=" ${GREEN}+${LINES_ADDED}${RST}${RED}-${LINES_REMOVED}${RST}"
fi

# Cache hit ratio
CACHE_HIT=""
if [[ "$CACHE_READ" -gt 0 || "$CACHE_CREATE" -gt 0 ]]; then
    CACHE_TOTAL=$((CACHE_READ + CACHE_CREATE))
    if [[ $CACHE_TOTAL -gt 0 ]]; then
        CACHE_PCT=$((CACHE_READ * 100 / CACHE_TOTAL))
        CACHE_HIT=" ${DIM}cache:${RST}${CACHE_PCT}%"
    fi
fi

# Token count (compact)
TOKEN_DISPLAY=""
if [[ "$TOTAL_IN" -gt 0 ]]; then
    if [[ "$TOTAL_IN" -ge 1000000 ]]; then
        IN_K="$((TOTAL_IN / 1000))k"
    elif [[ "$TOTAL_IN" -ge 1000 ]]; then
        IN_K="$((TOTAL_IN / 1000))k"
    else
        IN_K="$TOTAL_IN"
    fi
    TOKEN_DISPLAY=" ${DIM}tok:${RST}${IN_K}"
fi

LINE2="${CYAN}${BOLD}${MODEL}${RST} ${BAR_COLOR}${BAR}${RST} ${PCT}% ${DIM}|${RST} ${YELLOW}${COST_FMT}${RST} ${DIM}${TIME_FMT}${RST}${CHANGES}${CACHE_HIT}"

printf '%s\n' "$LINE2"
