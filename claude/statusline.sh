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
TRANSCRIPT=$(echo "$INPUT" | jq -r '.transcript_path // ""')
SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // "default"')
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

# ── GitHub repo URL (for clickable PR links) ─────────────────────────
REPO_URL=""
if git -C "$CWD" rev-parse --git-dir &>/dev/null; then
    REMOTE=$(git -C "$CWD" remote get-url origin 2>/dev/null || echo "")
    # Normalize git@github.com:org/repo.git -> https://github.com/org/repo
    REPO_URL=$(echo "$REMOTE" | sed 's|git@github\.com:|https://github.com/|' | sed 's|\.git$||')
fi

# ── PS1-derived: dir + branch ────────────────────────────────────────
DIR_NAME=$(basename "$CWD")
PARENT_NAME=$(basename "$(dirname "$CWD")")
SHORT_PATH="${PARENT_NAME}/${DIR_NAME}"

BRANCH=""
if git -C "$CWD" rev-parse --git-dir &>/dev/null; then
    BRANCH=$(git -C "$CWD" branch --show-current 2>/dev/null || echo "")
fi

# ── PR tracking ──────────────────────────────────────────────────────
PR_SEEN_FILE="$CACHE_DIR/pr_seen_${SESSION_ID}"
PR_STATUS_CACHE="$CACHE_DIR/pr_status"
CURRENT_BRANCH_PR_CACHE="$CACHE_DIR/current_branch_pr_$(echo "$BRANCH" | tr '/' '_')"

touch "$PR_SEEN_FILE"

# Scan transcript for PR references (#NNN) and add to seen list
if [[ -n "$TRANSCRIPT" && -f "$TRANSCRIPT" ]]; then
    { grep -oE '#[0-9]+' "$TRANSCRIPT" 2>/dev/null || true; } | sort -u | while read -r pr_ref; do
        pr_num="${pr_ref#\#}"
        # Only track reasonable PR numbers (1-99999)
        if [[ "$pr_num" -gt 0 && "$pr_num" -lt 100000 ]]; then
            if ! grep -q "^${pr_num}$" "$PR_SEEN_FILE" 2>/dev/null; then
                echo "$pr_num" >> "$PR_SEEN_FILE"
            fi
        fi
    done
fi

# Get current branch's PR (cached for 60s)
CURRENT_PR=""
if [[ -n "$BRANCH" ]]; then
    if [[ -f "$CURRENT_BRANCH_PR_CACHE" ]] && \
       [[ $(($(date +%s) - $(stat -f %m "$CURRENT_BRANCH_PR_CACHE" 2>/dev/null || echo 0))) -lt 60 ]]; then
        CURRENT_PR=$(cat "$CURRENT_BRANCH_PR_CACHE")
    else
        CURRENT_PR=$(gh pr view "$BRANCH" --json number --jq '.number' 2>/dev/null || echo "")
        echo "$CURRENT_PR" > "$CURRENT_BRANCH_PR_CACHE"
        # Also add to seen list
        if [[ -n "$CURRENT_PR" ]] && ! grep -q "^${CURRENT_PR}$" "$PR_SEEN_FILE" 2>/dev/null; then
            echo "$CURRENT_PR" >> "$PR_SEEN_FILE"
        fi
    fi
fi

# Check PR status (cached per PR for 120s)
# Returns: "uptodate", "behind", "conflicted", or "unknown"
get_pr_status() {
    local pr_num="$1"
    local cache_file="${PR_STATUS_CACHE}_${pr_num}"

    if [[ -f "$cache_file" ]] && \
       [[ $(($(date +%s) - $(stat -f %m "$cache_file" 2>/dev/null || echo 0))) -lt 120 ]]; then
        cat "$cache_file"
        return
    fi

    local status="unknown"
    local pr_json
    pr_json=$(gh pr view "$pr_num" --json mergeable,mergeStateStatus,baseRefName,headRefOid 2>/dev/null || echo "")

    if [[ -n "$pr_json" ]]; then
        local mergeable merge_state base_ref
        mergeable=$(echo "$pr_json" | jq -r '.mergeable // ""')
        merge_state=$(echo "$pr_json" | jq -r '.mergeStateStatus // ""')
        base_ref=$(echo "$pr_json" | jq -r '.baseRefName // "master"')

        if [[ "$mergeable" == "CONFLICTING" || "$merge_state" == "DIRTY" ]]; then
            status="conflicted"
        elif [[ "$merge_state" == "BEHIND" ]]; then
            status="behind"
        elif [[ "$merge_state" == "CLEAN" || "$merge_state" == "HAS_HOOKS" || "$merge_state" == "UNSTABLE" ]]; then
            status="uptodate"
        elif [[ "$merge_state" == "BLOCKED" ]]; then
            status="blocked"
        else
            # Check if branch is behind master
            local base_head pr_head_ref
            pr_head_ref=$(echo "$pr_json" | jq -r '.headRefOid // ""')
            if [[ -n "$pr_head_ref" ]]; then
                local behind_count
                behind_count=$(gh api "repos/{owner}/{repo}/compare/${pr_head_ref}...${base_ref}" --jq '.behind_by' 2>/dev/null || echo "0")
                if [[ "$behind_count" -gt 0 ]]; then
                    status="behind"
                else
                    status="uptodate"
                fi
            fi
        fi
    fi

    echo "$status" > "$cache_file"
    echo "$status"
}

# OSC 8 hyperlink helper: \e]8;;URL\aTEXT\e]8;;\a
osc_link() {
    local url="$1" text="$2"
    printf '\033]8;;%s\033\\%s\033]8;;\033\\' "$url" "$text"
}

# Colorize a PR number based on status, wrapped in a clickable link
colorize_pr() {
    local pr_num="$1"
    local status
    status=$(get_pr_status "$pr_num")

    local color
    case "$status" in
        uptodate)   color="$GREEN" ;;
        behind)     color="$YELLOW" ;;
        conflicted) color="$RED" ;;
        blocked)    color="$MAGENTA" ;;
        *)          color="$DIM" ;;
    esac

    local label
    label="${color}#${pr_num}${RST}"

    if [[ -n "$REPO_URL" ]]; then
        # OSC 8 hyperlink: ESC ] 8 ; ; URL ST  TEXT  ESC ] 8 ; ; ST
        printf '%s' $'\033]8;;'"${REPO_URL}/pull/${pr_num}"$'\033\\'"${label}"$'\033]8;;\033\\'
    else
        printf '%s' "$label"
    fi
}

# Build PR display string
PR_DISPLAY=""
if [[ -s "$PR_SEEN_FILE" ]]; then
    # Collect other PRs (not the current branch PR), most recently added last
    OTHER_PRS=()
    while IFS= read -r pr_num; do
        [[ -z "$pr_num" ]] && continue
        [[ "$pr_num" == "$CURRENT_PR" ]] && continue
        OTHER_PRS+=("$pr_num")
    done < "$PR_SEEN_FILE"

    # Reverse so most recently seen is first
    REVERSED_PRS=()
    for ((i=${#OTHER_PRS[@]}-1; i>=0; i--)); do
        REVERSED_PRS+=("${OTHER_PRS[$i]}")
    done

    # Build the display
    PR_PARTS=""
    if [[ -n "$CURRENT_PR" ]]; then
        PR_PARTS=$(colorize_pr "$CURRENT_PR")
    fi

    if [[ ${#REVERSED_PRS[@]} -gt 0 ]]; then
        OTHER_STR=""
        # Show up to 5 other PRs
        COUNT=0
        for pr in "${REVERSED_PRS[@]}"; do
            [[ $COUNT -ge 5 ]] && break
            if [[ -n "$OTHER_STR" ]]; then
                OTHER_STR="${OTHER_STR} "
            fi
            OTHER_STR="${OTHER_STR}$(colorize_pr "$pr")"
            COUNT=$((COUNT + 1))
        done

        if [[ ${#REVERSED_PRS[@]} -gt 5 ]]; then
            REMAINING=$(( ${#REVERSED_PRS[@]} - 5 ))
            OTHER_STR="${OTHER_STR} ${DIM}+${REMAINING}${RST}"
        fi

        if [[ -n "$PR_PARTS" ]]; then
            PR_PARTS="${PR_PARTS} ${DIM}|${RST} ${OTHER_STR}"
        else
            PR_PARTS="$OTHER_STR"
        fi
    fi

    if [[ -n "$PR_PARTS" ]]; then
        PR_DISPLAY=" ${DIM}(${RST}${PR_PARTS}${DIM})${RST}"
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

# Monthly spend from /api/oauth/usage (cached 300s)
MONTHLY_DISPLAY=""
USAGE_CACHE="$CACHE_DIR/monthly_usage"
NOW=$(date +%s)
CACHE_AGE=$(( NOW - $(stat -f %m "$USAGE_CACHE" 2>/dev/null || echo 0) ))

if [[ ! -f "$USAGE_CACHE" ]] || [[ $CACHE_AGE -gt 300 ]]; then
    SESSION_TOKEN=$(security find-generic-password -s "claude.ai" -w 2>/dev/null || true)
    if [[ -n "$SESSION_TOKEN" ]]; then
        USAGE_JSON=$(curl -sf --max-time 5 \
            -H "Authorization: Bearer $SESSION_TOKEN" \
            -H "Cookie: sessionKey=$SESSION_TOKEN" \
            "https://claude.ai/api/oauth/usage" 2>/dev/null || echo "")
        if echo "$USAGE_JSON" | jq -e '.extra_usage.monthly_limit' &>/dev/null; then
            echo "$USAGE_JSON" > "$USAGE_CACHE"
        fi
    fi
fi

if [[ -f "$USAGE_CACHE" ]]; then
    M_USED=$(jq -r '.extra_usage.used_credits // 0' "$USAGE_CACHE")
    M_LIMIT=$(jq -r '.extra_usage.monthly_limit // 0' "$USAGE_CACHE")
    M_UTIL=$(jq -r '.extra_usage.utilization // 0' "$USAGE_CACHE" | cut -d. -f1)

    if [[ "$M_LIMIT" -gt 0 ]]; then
        M_USED_D=$(awk "BEGIN {printf \"%.0f\", $M_USED / 100}")
        M_LIMIT_D=$(awk "BEGIN {printf \"%.0f\", $M_LIMIT / 100}")

        if [[ "$M_UTIL" -ge 90 ]]; then M_COLOR="$RED"
        elif [[ "$M_UTIL" -ge 70 ]]; then M_COLOR="$YELLOW"
        else M_COLOR="$GREEN"; fi

        MONTHLY_DISPLAY=" ${DIM}|${RST} ${M_COLOR}Monthly: \$${M_USED_D}/${M_LIMIT_D} (${M_UTIL}%)${RST}"
    fi
fi

LINE2="${CYAN}${BOLD}${MODEL}${RST} ${BAR_COLOR}${BAR}${RST} ${PCT}% ${DIM}|${RST} ${YELLOW}${COST_FMT}${RST} ${DIM}${TIME_FMT}${RST}${CHANGES}${CACHE_HIT}${MONTHLY_DISPLAY}"

printf '%s\n' "$LINE2"
