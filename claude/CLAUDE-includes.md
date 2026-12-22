# CLAUDE.md includes from personal dotfiles

## When in Plan mode

Unless instructed otherwise, create plans that are scoped to a repo within that repo itself, in a `CLAUDE_PLANS/` directory, with short descriptive names following an auto-incrementing number.

Example:

```text
my-repo/
└── CLAUDE_PLANS/
    ├── 001-add-auth-flow.md
    ├── 002-refactor-billing-api.md
    └── 003-fix-dashboard-loading-state.md
```

Do *not* `.gitignore` or _commit_ these documents and leave them untracked, unless instructed otherwise.

## When writing a Github PR description

- try to find and use a PR template from the repo
- keep each section minimal, no more than a sentence or two
- keep casual, reduce jargon, maximize readability.

## When iterating on code in a Github Draft PR

If we're actively working on code that has a Draft PR in Github already, commit and push changes eagerly.

## When pushing code to a branch that has an open PR

Keep the PR title and description up to date.
Let me know if any comments on the PR should be responded to.

## When Commenting on Github PRs

- Always *sign* the commit. Something like `"– Claude Code <model>"`
- Commenting directly on a code blob (diff) is usually best, but when appropriate file-level comments or PR-level comments can be good ttoo.

## When writing code comments

- Probably just DON'T. I tend to not like code-comments unless:
  - there is an existing pattern using them (consistency wins!)
  - they are very high value and describe the WHY, not the what.

- Consider:
  - omitting the code comment
  - writing a Github comment instead (if there is a DRAFT PR). These are great when documenting justification for a *change*.

## When committing

If I don't explicitly tell you *how* to commit a specific change, then default to making small semantic commits that *do one thing*.

## When referencing Github PRs

Always link out to the actual PR in Github.
Do `[#123](https://github.com/org/repo/pull/123)` instead of `#123`.

## When running tests & checks against Node/NPM projects

Prefer `npm runscripts` from `package.json` over ad-hoc invocations of tools.

## When generating reports or artifacts or research summaries, etc...

If I don't specify the format, assume I want HTML for anything non-trivial.

HTML reports should be extremely easy to scan and understand at a high level.

Jargon should be minimzed, language should be simple/accessible.

The report should provide detail, and go deep where appropriate, but the depth should be hidden.
I imagine a world where I can read through the whole doc top to bottom in just a minute.
But within the same report, interacting with it lets me dig deeper and learn a LOT.
Especially when paired with relevant external links.

The report should link out to external references/documents whenever possible.
That should include PRs, Jira tickets, websites, etc...
It should *not* include internal plans, uncommited, work, etc...
The most important links should be highly visible and in front of me.
I highly value good intunitive UX.

Assume I'll be sharing things externally and keep it valuable,
