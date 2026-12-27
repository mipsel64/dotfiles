#!/usr/bin/env bash
# zsh, tmux and nvim settings for a Linux box, without root. Safe to run again.
#   curl -fsSL https://lj.m64.sh | bash
set -euo pipefail

DOTFILES=$HOME/.dotfiles
OMZ=$HOME/.oh-my-zsh

# pinned <github repo> <commit> <dir>
pinned() {
  git init -q "$3"
  git -C "$3" fetch -q --depth 1 "https://github.com/$1.git" "$2"
  git -C "$3" checkout -q FETCH_HEAD
}

# link <path in the repo> <path in $HOME>
link() {
  local dest=$HOME/$2
  mkdir -p "$(dirname "$dest")"
  if [ -e "$dest" ] && [ ! -L "$dest" ]; then
    mv -T --backup=numbered "$dest" "$dest.bak"
  fi
  ln -sfn "$DOTFILES/$1" "$dest"
}

# In a function, so that bash runs nothing if the download stops halfway.
main() {
  [ "$(uname)" = Linux ] || { echo "error: this script is for Linux only" >&2; exit 1; }
  for tool in git zsh tmux nvim; do
    command -v "$tool" >/dev/null || { echo "error: $tool is not installed" >&2; exit 1; }
  done

  echo "==> dotfiles"
  # The commit with the settings to use. lj.m64.sh is pinned too: after a change here, point it at the new commit.
  pinned mipsel64/dotfiles 88e581ec6728e02042bfe1ed0a5879679ac0b90e "$DOTFILES"

  echo "==> oh-my-zsh"
  pinned ohmyzsh/ohmyzsh 85eb471f60886ff4344dc7ede65b247640ccb287 "$OMZ"
  pinned zsh-users/zsh-autosuggestions 85919cd1ffa7d2d5412f6d3fe437ebdbeeec4fc5 "$OMZ/custom/plugins/zsh-autosuggestions"
  pinned zsh-users/zsh-syntax-highlighting 018091c7374aaa1ff5dd352e9c180fbe3dcdab28 "$OMZ/custom/plugins/zsh-syntax-highlighting"
  pinned zsh-users/zsh-history-substring-search a0bdb0d47dbaba31dba2db7af8c48a5d9c74049a "$OMZ/custom/plugins/zsh-history-substring-search"

  link zshrc .zshrc
  link tmux.conf .tmux.conf
  link .config/nvim .config/nvim

  echo "==> nvim plugins"
  # init.lua would clone the latest lazy.nvim; take the commit in the lock file instead.
  local lock=.config/nvim/lazy-lock.json lazy=$HOME/.local/share/nvim/lazy/lazy.nvim
  if [ ! -d "$lazy" ]; then
    git clone -q --filter=blob:none https://github.com/folke/lazy.nvim.git "$lazy"
    git -C "$lazy" checkout -q "$(sed -n 's/.*"lazy.nvim".*"commit": "\([0-9a-f]*\)".*/\1/p' "$DOTFILES/$lock")"
  fi
  mkdir -p "$HOME/.cache"
  nvim --headless "+Lazy! restore" +qa </dev/null >"$HOME/.cache/bootstrap-nvim.log" 2>&1
  git -C "$DOTFILES" checkout -q "$lock" # lazy.nvim rewrites it, which would block the next checkout

  printf '\nDone. Run: exec zsh\n'
}

main
