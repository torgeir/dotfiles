#!/usr/bin/env bash
for f in \
  ideavimrc \
  zsh \
  zshrc \
  gitconfig \
  gitattributes \
  inputrc \
  vimrc \
  fzfrc \
  skhdrc \
  screenrc \
  tmux.conf;
do
  echo installing $PWD/$f to ~/.$f
  ln -sf $PWD/$f $HOME/.$f
done

# single files, as the target folders also hold state that is not in this repo
for pair in \
  claude/settings.json:.claude/settings.json \
  config/opencode/plugins/tmux.js:.config/opencode/plugins/tmux.js;
do
  src=${pair%%:*}
  dst=$HOME/${pair#*:}
  echo installing $PWD/$src to $dst
  mkdir -p "$(dirname "$dst")"
  ln -sf "$PWD/$src" "$dst"
done
