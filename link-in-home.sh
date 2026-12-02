#!/usr/bin/env bash
# nothing that exists is replaced: home-manager may own these links, and in a
# docker-ai container some folders are shared with the host. delete a file to
# have it linked or copied again.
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
  dst=$HOME/.$f
  # -L too, a link to a path that doesn't exist here is still in the way
  if [[ -e $dst || -L $dst ]]; then
    echo "warning: $dst exists, not linking $f (delete it and run again to update)" >&2
    continue
  fi
  echo linking $PWD/$f to $dst
  # -n: if a linked dir shows up after the check, fail instead of linking into it
  ln -sn "$PWD/$f" "$dst"
done

# single files, copied: the target folders also hold state that is not in this repo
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
