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
  ln -sfn $PWD/$f $HOME/.$f
done

# single files, copied only when missing: the target folders also hold state that is
# not in this repo, and docker-ai shares the host's ~/.claude with its containers, so
# an existing file or link (even one pointing at a path only the host has) is kept
for pair in \
  claude/settings.json:.claude/settings.json \
  config/opencode/plugins/tmux.js:.config/opencode/plugins/tmux.js;
do
  src=${pair%%:*}
  dst=$HOME/${pair#*:}
  if [[ -e $dst || -L $dst ]]; then
    echo "warning: $dst exists, not copying $src (delete it and run again to update)" >&2
    continue
  fi
  echo copying $PWD/$src to $dst
  mkdir -p "$(dirname "$dst")"
  cp "$PWD/$src" "$dst"
done
