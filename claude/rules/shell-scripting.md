---
paths: **/*.sh
---

# Shell Scripting Rules

- Handle errors explicitly instead of relying on `set -e` / `pipefail`.
  - Their exceptions are undocumented and version-dependent (immune inside `if`/`&&`/`||` conditions, inside command substitutions, and masked by `local`), so a real failure can be silently swallowed — including skipping past your own error-handling code — before you ever see it. See [BashFAQ/105](https://mywiki.wooledge.org/BashFAQ/105).
  - Check exit codes where a failure matters: `if ! cmd; then ...`.
  - When looping over independent items (files, resources, etc.), don't let one failure abort the whole run: collect failures as you go, keep processing the rest, then report and exit non-zero with a summary at the end.
