# https://htr3n.github.io/2018/07/faster-zsh/
# profiling
#zmodload zsh/zprof
# type zprof when the shell has loaded

# emacs tramp mode
[[ $TERM == "dumb" ]] && unsetopt zle && PS1='$ ' && return

# -z True if the length of string is zero.
# -n True if the length of string is non-zero.

# man [
if [[ -n "$INSIDE_EMACS" ]]; then
  # don't
else
  # TODO try catppuccin-mocha
  # [[ -f "$HOME/.cache/wal/sequences" ]] && cat ~/.cache/wal/sequences
fi

source "$HOME/.config/dotfiles/source/aliases"

# default owner rw
DEFAULT_UMASK=77
umask $DEFAULT_UMASK
# umask -S
#   u=rwx,g=,o=

# make gpg from emacs prompt in shell (may need to open emacs from command line)
# linux likes this.
export GPG_TTY=$TTY

# fzf keybinds (c-t, m-c, c-r) and ** completion
# fzf-tab is loaded after these, after compinit, so it takes over <tab>
folder=$(fzf-share 2> /dev/null)
if [ -d "$folder" ]; then
   source "$folder"/completion.zsh
   source "$folder"/key-bindings.zsh
else
  # any other fzf, e.g. homebrew's or the one in docker-ai. fzf older than
  # 0.48 has no --zsh, then there are no keybinds
  fzf_bin=$(command -v fzf || echo /opt/homebrew/bin/fzf)
  if [[ -x $fzf_bin ]] && fzf_zsh=$($fzf_bin --zsh 2> /dev/null); then
    eval "$fzf_zsh"
  fi
  unset fzf_bin fzf_zsh
fi

# e.g. C-o describe-key-briefly <ret>
bindkey '^O' execute-named-cmd
bindkey '^H' describe-key-briefly

# up and down dir with cmd-<up|down>
bindkey "^[^[[A" cd_parent
bindkey "^[^[[B" cd_undo

# alt-<left|right> moves by word, alt-<up|down> goes up and back down dirs
# tmux sends alt-arrows as xterm modifier sequences, ;3 is alt
bindkey '^[[1;3D' backward-word
bindkey '^[[1;3C' forward-word
bindkey '^[[1;3A' cd_parent
bindkey '^[[1;3B' cd_undo

# gpg
function gpg_sign_something_to_check_cached_key_presens() {
  # alternatively,
  # if gpg --pinentry-mode error --local-user 922E681804CA8D82F1FAFCB177836712DAEA8B95 -aso /dev/null <(echo 1234) 2> /dev/null; then
  echo "1234" | gpg --local-user 922E681804CA8D82F1FAFCB177836712DAEA8B95 -as -
}
function gpg_restart_agent() {
  killall gpg-agent && gpg-connect-agent reloadagent /bye
}
function gpg_reload_agent() {
  echo RELOADAGENT | gpg-connect-agent > /dev/null
}
function gpg_cache_test() {
  if ! timeout 5s gpg -q --batch -d ~/.authinfo.gpg; then
     echo "could not decrypt, password was not preset in gpg"
     return 1
  fi
}

# gradle autocomplete
fpath=($HOME/.local/state/zsh/gradle-completion $fpath)

# register autoloads
fpath=($HOME/.zsh/autoloads $fpath)
# by full path, so the stubs remember the dir and still load when the
# functions are copied to a shell without this fpath
autoload $HOME/.zsh/autoloads/*(N)

# prompt, the old oh-my-posh one in plain zsh
#
#   user ~/path/to/dir  branch +1 ·2 ?1 ↑2 ↓1                2.3s
#   ❯ _                                              tooltip
#
# magenta user, blue path, green branch, git counts like the emacs git-repos-status:
# +staged ·unstaged ?untracked ↑ahead ↓behind the upstream, only the
# ones that aren't zero. yellow execution time when over a second. ❯ turns
# red after a failing command, ssh user@host and job count go in front of it.
# a blank line separates the prompt from the output above. typing git, node, npm, java etc shows
# versions or npm scripts to the right
if [[ $TERM_PROGRAM != Apple_Terminal ]]; then
  autoload -Uz add-zsh-hook add-zle-hook-widget
  zmodload zsh/datetime

  # osc 133 prompt start mark, tmux jumps between these in copy mode
  _prompt_mark=
  [[ -n $TMUX ]] && _prompt_mark=$'%{\e]133;A\e\\%}'
  _prompt_first=1
  PS2='%F{green}❯❯%f '

  _prompt_preexec () { _prompt_start=$EPOCHREALTIME }
  add-zsh-hook preexec _prompt_preexec

  _prompt_precmd () {
    local exit=$? LC_NUMERIC=C
    local dir=${PWD/#$HOME/\~} ref took line2 nl=$'\n' br=$'\n'

    # branch and counts from one git status: +staged, dot unstaged, ?untracked,
    # up arrow ahead of and down arrow behind the upstream
    local line oid st stc
    local -a ab
    local -i staged unstaged untracked ahead behind
    for line in ${(f)"$(command git status --porcelain=v2 --branch 2>/dev/null)"}; do
      case $line in
        '# branch.oid '*) oid=${line#\# branch.oid } ;;
        '# branch.head '*) ref=${line#\# branch.head } ;;
        '# branch.ab '*) ab=(${=line#\# branch.ab }); ahead=${ab[1]#+}; behind=${ab[2]#-} ;;
        [12]' '*) [[ ${line[3]} != . ]] && (( staged++ )); [[ ${line[4]} != . ]] && (( unstaged++ )) ;;
        'u '*) (( unstaged++ )) ;;
        '? '*) (( untracked++ )) ;;
      esac
    done
    if [[ $ref == '(detached)' ]]; then
      ref=$'\uf417'${oid[1,7]}
    elif [[ -n $ref ]]; then
      ref=$'\ue0a0 '${ref[1,25]}
    fi
    local dot=$'\u00b7' up=$'\u2191' down=$'\u2193'
    (( staged ))    && st+=" +$staged"         stc+=" %F{green}+$staged%f"
    (( unstaged ))  && st+=" $dot$unstaged"    stc+=" %F{yellow}$dot$unstaged%f"
    (( untracked )) && st+=" ?$untracked"      stc+=" %F{8}?$untracked%f"
    (( ahead ))     && st+=" $up$ahead"        stc+=" %F{cyan}$up$ahead%f"
    (( behind ))    && st+=" $down$behind"     stc+=" %F{red}$down$behind%f"

    if [[ -n $_prompt_start ]]; then
      local -i ms=$(( (EPOCHREALTIME - _prompt_start) * 1000 )) s
      (( s = ms / 1000 ))
      if (( s >= 3600 )); then took="$(( s / 3600 ))h $(( s % 3600 / 60 ))m $(( s % 60 ))s"
      elif (( s >= 60 )); then took="$(( s / 60 ))m $(( s % 60 ))s"
      elif (( ms >= 1000 )); then printf -v took '%.1fs' $(( ms / 1000.0 ))
      fi
      unset _prompt_start
    fi

    # first line, with the execution time right aligned when it fits
    local plain="$USERNAME $dir${ref:+ $ref$st }"
    local line1="%F{magenta}%n%f %F{blue}${dir//\%/%%}%f"
    [[ -n $ref ]] && line1+=" %F{green}${ref//\%/%%}%f$stc "
    local -i pad=$(( COLUMNS - 1 - ${(m)#plain} - ${#took} ))
    [[ -n $took ]] && (( pad > 0 )) && line1+="${(l:pad:: :)}%F{yellow}$took%f"

    [[ -n $SSH_CONNECTION ]] && line2+=$'%F{yellow}\ueba9 %n%F{#ff5555}@%F{yellow}%m%f '
    (( ${#jobstates} )) && line2+="%F{red}${#jobstates}%f "
    local arrow="%F{green}❯%f "
    (( exit )) && arrow="%F{red}❯%f "

    (( _prompt_first )) && nl= && _prompt_first=0
    PROMPT="$_prompt_mark$nl$line1$br$line2$arrow"
    RPROMPT=
    _prompt_tip_cmd=
    unset OMP_JAVA_VERSION OMP_NODE_VERSION OMP_NPM_VERSION
    print -Pn '\e]2;zsh in %1~\a'
  }
  add-zsh-hook precmd _prompt_precmd

  setopt transient_rprompt

  # tooltips, looked up the first time the command is typed after each prompt
  _prompt_tooltip () {
    local -a words=(${(z)BUFFER})
    local cmd=$words[1] tip=
    [[ $cmd == $_prompt_tip_cmd ]] && return
    _prompt_tip_cmd=$cmd
    case $cmd in
      java|javac|javap|gradle|gw|mvn|kotlin)
        [[ -n $OMP_JAVA_VERSION ]] || prompt_t_java; tip=" $OMP_JAVA_VERSION" ;;
      npm) prompt_t_npm; tip=" $OMP_NPM_SCRIPTS" ;;
      node) [[ -n $OMP_NODE_VERSION ]] || prompt_t_node; tip=" $OMP_NODE_VERSION $OMP_NPM_VERSION" ;;
      git) [[ -n $OMP_GIT_VERSION ]] || prompt_t_git; tip=$OMP_GIT_VERSION ;;
    esac
    [[ -z $tip && -z $RPROMPT ]] && return
    RPROMPT=
    [[ -n $tip ]] && RPROMPT="%F{#193549}${tip//\%/%%}%f"
    zle .reset-prompt
  }
  add-zle-hook-widget line-pre-redraw _prompt_tooltip
fi


# https://thevaluable.dev/zsh-completion-guide-examples/
# find new executables in $PATH automatically
zstyle ':completion:*' rehash true
# fzf-tab replaces the completion menu
zstyle ':completion:*' menu no
zstyle ':completion:*' file-list all
zstyle ':completion:*' group-name ''

# cd fuzzy
zstyle ':completion:*' matcher-list '' '' 'm:{[:lower:]}={[:upper:]} m:{[:lower:][:upper:]}={[:upper:][:lower:]} r:|[._-]=** r:|=** l:|=*'

# colored files in completion lists
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
# fzf-tab ignores escape sequences here, plain text enables group headers
zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':completion:*:warnings' format ' %F{red}-- no matches found --%f'

# !shell aliases in ~/.gitconfig can't be expanded by _git, so complete them
# like the command they wrap. _git calls _git-<subcommand> when it exists
_git-co() { _git-checkout "$@" }
_git-dft() { _git-diff "$@" }
_git-dfp() { _git-diff "$@" }
_git-lgp() { _git-log "$@" }
_git-lgt() { _git-log "$@" }
_git-lgd() { _git-log "$@" }
_git-mb() { _git-merge-base "$@" }

# fzf-tab https://github.com/Aloxaf/fzf-tab
# reuse FZF_DEFAULT_OPTS from ~/.fzfrc (c-j accept, colors, m-p/m-n preview scroll)
zstyle ':fzf-tab:*' use-fzf-default-opts yes
# switch completion groups with shift-left and shift-right, < and > stay typeable
zstyle ':fzf-tab:*' switch-group 'shift-left' 'shift-right'
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 -a --color=always --group-directories-first $realpath'
# show as a popup inside tmux
# zstyle ':fzf-tab:*' fzf-command ftb-tmux-popup

autoload -U select-word-style
select-word-style bash
# export WORDCHARS="*?._-=[]~/&;!#$%^(^(){}<>"
export WORDCHARS=""

# https://github.com/CeleritasCelery/emacs-native-shell-complete
export HISTCONTROL=ignoreboth

# allow bash style comments in interactive shells
setopt interactivecomments

# faster compinit, the full one with the security check only when the dump is
# missing or over a day old
autoload -Uz compinit
fresh=(${ZDOTDIR:-$HOME}/.zcompdump(N.mh-24))
if (( $#fresh )); then
  compinit -C
else
  # compinit only rewrites an unchanged dump, touch it so the next day starts over
  compinit && touch ${ZDOTDIR:-$HOME}/.zcompdump
fi
unset fresh

# faster compdump
{
  # Compile zcompdump, if modified, to increase startup speed.
  zcompdump="${ZDOTDIR:-$HOME}/.zcompdump"
  if [[ -s "$zcompdump" && (! -s "${zcompdump}.zwc" || "$zcompdump" -nt "${zcompdump}.zwc") ]]; then
    zcompile "$zcompdump"
  fi
  # Execute code in the background to not affect the current session
} &!

# load zsh plugins
# fzf-tab must come after compinit, but before plugins that wrap widgets
export ZSH_AUTOSUGGEST_STRATEGY=(history completion)
# skip suggestions and highlighting on lines over 500 chars, so a huge paste
# cannot make the plugins eat all memory
export ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=500
export ZSH_HIGHLIGHT_MAXLENGTH=500
# fzf-tab wraps whatever <tab> is bound to when it loads. fzf's completion.zsh
# already bound it to fzf-completion, which below falls back to fzf-tab: reset
# it to plain completion first to avoid infinite recursion
bindkey '^I' expand-or-complete
for plug in \
  $HOME/.local/state/zsh/fzf-tab/fzf-tab.plugin.zsh \
  $HOME/.local/state/zsh/zsh-autosuggestions/zsh-autosuggestions.zsh \
  $HOME/.local/state/zsh/zsh-history-substring-search/zsh-history-substring-search.zsh \
  $HOME/.local/state/zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh;
do
  if [[ -f $plug ]]; then
    #echo "Loading plugin $plug"
    source $plug
  fi
done

# let fzf's <tab> handle **<tab> (and _fzf_complete_* functions, see ~/.fzfrc),
# and fall back to fzf-tab for everything else
if (( $+widgets[fzf-tab-complete] && $+widgets[fzf-completion] )); then
  fzf_default_completion=fzf-tab-complete
  bindkey '^I' fzf-completion
fi

if (( $+widgets[history-substring-search-up] )); then
  # debug these codes with cat -v
  bindkey "^[p" history-substring-search-up
  bindkey "^[n" history-substring-search-down
fi

if (( $+widgets[autosuggest-toggle] )); then
  # ^T is fzf's file widget, bound above, so autosuggest-toggle is left unbound

  # no good: bindkey "^I" autosuggest-accept _files
  # tab is a bad idea, it prevents triggering complete of directories
  # you should learn to use right arrow or c-e instead
fi

# enable ctrl-x-e to edit command line
autoload -U edit-command-line
# emacs style
zle -N edit-command-line
bindkey '^xe' edit-command-line
bindkey '^x^e' edit-command-line

export PATH=$HOME/bin:$HOME/.local/bin:$PATH

case $(uname) in
  Darwin)
    if [[ -d /usr/local/Caskroom/google-cloud-sdk/latest/google-cloud-sdk ]]; then
      # Update PATH for the Google Cloud SDK.
      source /usr/local/Caskroom/google-cloud-sdk/latest/google-cloud-sdk/path.zsh.inc
      # Enable zsh completion for gcloud.
      source /usr/local/Caskroom/google-cloud-sdk/latest/google-cloud-sdk/completion.zsh.inc
    fi
    
    # don't type the password on every git pull
    # only add keys if theyre not already added
    if [ -z "$(ssh-add -l)" ]; then
      ssh-add -K ~/.ssh/id_ed25519 &>/dev/null
    fi
    ;;
  Linux)

    # don't type the password on every git pull
    # only add keys if theyre not already added. ssh-add -l exits 1 when the
    # agent has no keys, 2 when there is no agent, e.g. in docker-ai
    if command -v ssh-add &> /dev/null; then
      ssh-add -l &> /dev/null
      (( $? == 1 )) && ssh-add
    fi
    ;;
esac

HISTFILE=~/.zsh_history
setopt hist_expire_dups_first
HISTSIZE=1000
SAVEHIST=800
# dont store space prefixed commands in history
setopt hist_ignore_space
# flush to file as commands are written
# read it always so other tabs see it
setopt sharehistory

# debug escape codes with cat
# directory keybindings, c-up and c-down
cd_undo()   { popd     && zle accept-line }
cd_parent() { pushd .. && zle accept-line }
zle -N cd_parent
zle -N cd_undo
bindkey '^[[1;5A' cd_parent
bindkey '^[[1;5B' cd_undo

# vi like completion menu select
zmodload zsh/complist
bindkey -M menuselect 'h' vi-backward-char
bindkey -M menuselect 'k' vi-up-line-or-history
bindkey -M menuselect 'l' vi-forward-char
bindkey -M menuselect 'j' vi-down-line-or-history

if [[ -n "$INSIDE_EMACS" ]]; then
  # don't
else
  self-insert-newline() { LBUFFER+=$'\n' }
  zle -N self-insert-newline
  bindkey '^J' self-insert-newline
fi

# zsh vim bindings
# set -o vi
set -o emacs

if [[ -n "$INSIDE_EMACS" ]]; then
  function e () {
    # on mac realpath is from brew coreutils
    vterm_cmd find-file "$(PATH=/usr/local/opt/coreutils/libexec/gnubin/:$PATH realpath "${@:-.}")"
  }
fi

# automatically change java version from .java-version file
_jdk_autoload_hook() {
  if [[ -f .java-version ]]; then
    echo "Found local .java-version in folder, switching to java version $(cat .java-version)"
    jdk "$(cat .java-version)"
  fi
}

# support setting umask for certain folders
_umask_hook() {
  if [[ -n $UMASK ]]; then
    umask $UMASK
  else
    umask $DEFAULT_UMASK
  fi
}

if command -v direnv &> /dev/null
then
  eval "$(direnv hook zsh)"
fi

source $HOME/.fzfrc

# https://github.com/akermu/emacs-libvterm#directory-tracking-and-prompt-tracking
if command -v autoload &> /dev/null
then
  autoload -U add-zsh-hook
  my_chpwd_hook (){
    _jdk_autoload_hook
    _umask_hook
    [[ -n $INSIDE_EMACS ]] && vterm_set_directory # only in vterm
    zoxide add "$(pwd)" >/dev/null &!
  }
  add-zsh-hook chpwd my_chpwd_hook

  # expose the last command line to tmux, shown in pane-border-format
  if [[ -n $TMUX ]]; then
    _tmux_last_cmd_hook () {
      tmux set -p @last_cmd "${1%%$'\n'*}" &!
      _tmux_ran=1
    }
    add-zsh-hook preexec _tmux_last_cmd_hook

    # exit code of the last command in pane-border-format. the prompt has an
    # osc 133 mark so copy mode can jump between prompts with [ and ], and
    # @prompt_lines lets prefix C-y find the first line of the prompt
    _tmux_precmd_hook () {
      local exit=$? nl=${PROMPT//[^$'\n']/}
      (( exit > 128 )) && [[ -n ${signals[exit-127]} ]] && exit=${signals[exit-127]}
      # one exit code per prompt in @exits, - when nothing ran, so copy mode can
      # show the exit code of the command under each prompt. appended, and the
      # whole list sent only when it is trimmed
      local e=${${_tmux_ran:+$exit}:--}
      unset _tmux_ran
      _tmux_exits+=($e)
      local -a exits=(set -p -a @exits " $e")
      if (( $#_tmux_exits > 1000 )); then
        _tmux_exits=(${_tmux_exits[-500,-1]})
        exits=(set -p @exits "$_tmux_exits")
      fi
      tmux set -p @last_exit $exit \; set -p @prompt_lines $(( ${#nl} + 1 )) \; $exits &!
    }
    add-zsh-hook precmd _tmux_precmd_hook

    # ctrl-l also clears the last command and exit code from the pane heading
    _tmux_clear_screen () {
      tmux set -pu @last_cmd \; set -pu @last_exit &!
      zle clear-screen
    }
    zle -N _tmux_clear_screen
    bindkey '^L' _tmux_clear_screen
  fi
fi

PROMPT_COMMAND='echo -ne "\033]2;$(whoami)@$(hostname)\033\\"'
precmd() { eval "$PROMPT_COMMAND" }

function prompt_t_node () {
  # fall back to $NODE_VERSION from ~/.config/dotfiles/source/exports
  if [[ -d $HOME/.nvm ]] &> /dev/null
  then
    NVM_NODE_VERSION=$(echo $NVM_BIN | sed -e "s#$HOME/.nvm/versions/node/##" | cut -d "/" -f1)
    export OMP_NODE_VERSION=${NVM_NODE_VERSION:-$NODE_VERSION}
    export OMP_NPM_VERSION=$(cat $HOME/.nvm/versions/node/$NODE_VERSION/lib/node_modules/npm/package.json | jq -r .version)
  else
    export OMP_NPM_VERSION=$(npm --version 2> /dev/null)
    export OMP_NODE_VERSION=$(node --version 2> /dev/null)
  fi
}

function prompt_t_npm () {
  export OMP_NPM_SCRIPTS=$([[ -f package.json ]] && cat package.json | jq -er '.scripts | keys? | sort | join(" ")' || echo "no scripts/package.json")
}

function prompt_t_java () {
  case $(uname) in
    Linux)
        export OMP_JAVA_VERSION=$(command -v java &>/dev/null && java --version | head -n 1 | awk '{print $1 " " $2}')
        #export OMP_GRADLE_VERSION=$(command -v gw &>/dev/null && gw --version | grep "Gradle" | awk '{print $1 " " $2}')
      ;;
    Darwin)
      if [ $(ls /Library/Java/JavaVirtualMachines/ | wc -l) != 0 ]; then
        export OMP_DEFAULT_JAVA=$(/usr/libexec/java_home)
        export OMP_JAVA_VERSION=$(echo ${JAVA_HOME:-$OMP_DEFAULT_JAVA} | tr "/" " " | awk '{print $4}')
      else
        export OMP_JAVA_VERSION=$(command -v java &>/dev/null && java --version | head -n 1 | awk '{print $1 " " $2}')
        #export OMP_GRADLE_VERSION=$(command -v gw &>/dev/null && gw --version | grep "Gradle" | awk '{print $1 " " $2}')
      fi
      ;;
  esac
}

function prompt_t_git () {
  export OMP_GIT_VERSION=$(command -v git &>/dev/null && git --version | awk '{print $3}')
}


# coreutils on path, gls etc.
if [[ -z $HOMEBREW_PREFIX ]]; then
  export PATH="$HOMEBREW_PREFIX/opt/coreutils/libexec/gnubin:$PATH"
fi

# git's own completion (#compdef git gitk), e.g. homebrew's, can shadow zsh's
# _git, and it ignores the _git-<alias> functions. load zsh's own _git instead
for f in $^fpath/_git(N); do
  read -r l < $f
  if [[ $l != '#compdef git gitk' ]]; then
    unfunction _git 2>/dev/null; autoload -Uz $f; break
  fi
done
unset f l

if [[ -f "$HOME/.zshrc-extra" ]]; then
  source "$HOME/.zshrc-extra"
fi
