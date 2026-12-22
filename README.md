# Zach's dotfiles

## Some random notes

### iTerm2 Terminal setup

I use iTerm2 as my terminal of choice, and version control its config here.

Notable configurations:

* **Natural Text Editing**
    * `⌥← / ⌥→` → move by word
    * `⌘← / ⌘→` → beginning / end of line

Configuration Instructions:

1. Download and install [iTerm2](https://iterm2.com/)
1. Open **iTerm2 → Settings → General → Settings** :
1. enable  `Load settings from a custom folder or URL` and set it to `$WORK/github.com/zachlysobey/dotfiles/iterm2`
1. turn on **Save changes** → **Automatically**
1. Click **Save Now**, then quit and reopen iTerm2.

### Homebrew

I use homebrew to install some stuff.

> https://brew.sh/

#### a sample of stuff I install with brew:

-   `brew install nvm`
    - *maybe not best with brew anymore*
-   `brew install tree`
-   `brew install eza`
    - *nicer `ls` and `tree`, used by my `treee` aliases*
-   `brew install bat`
    - *`cat` with syntax highlighting*
-   `brew install glow`
    - *renders markdown in the terminal*
-   `brew install thefuck`

### Aliasing stuff to the home directory

Examples:

```sh
# from this repo
DOTFILES=$(pwd)
ln -s $DOTFILES/.npmrc ~/.npmrc
ln -s $DOTFILES/.gitconfig ~/.gitconfig
```

### Claude Code global instructions

`claude/CLAUDE-includes.md` holds my global instructions for Claude Code. Import it from `~/.claude/CLAUDE.md`, which should be a real file with nothing but imports:

```md
@~/workspace/github.com/zachlysobey/dotfiles/claude/CLAUDE-includes.md
```

### Claude Code rules

`claude/rules/` holds my coding rules for Claude Code. Symlink each one into `~/.claude/rules`:

```sh
# from this repo
mkdir -p ~/.claude/rules
ln -s "$(pwd)/claude/rules/js-and-ts.md" ~/.claude/rules/
ln -s "$(pwd)/claude/rules/shell-scripting.md" ~/.claude/rules/
```

### Claude Code status line

`claude/statusline.sh` is my Claude Code status line. It needs `jq` and `gh`.

```sh
# from this repo
ln -s "$(pwd)/claude/statusline.sh" ~/.claude/statusline.sh
```

Then point to it in `~/.claude/settings.json`:

```json
"statusLine": {
  "type": "command",
  "command": "$HOME/.claude/statusline.sh",
  "padding": 1
}
```

### `oh-my-zsh`

I use `zsh` with `oh-my-zsh` instead of bash

> https://ohmyz.sh/

#### .zshrc config

I usually just `source` the relevant files from this repo in my `~/.zshrc`.

### VSCode setup


#### The `code` command

https://code.visualstudio.com/docs/setup/mac#_launching-from-the-command-line

#### other settings

I have `vscode/settings.json` here, but its kinda specific to AP stuff. I'm keeping it for reference for now.
