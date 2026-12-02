# https://gist.github.com/torgeir/dbe931351d91644f295ca8a296b8e4fb
# usage: ai [--no-state] [name [dir...]]
#   ai                          - fzf pick from all docker-ai-* containers
#   ai <name>                   - create/attach to docker-ai-<name>, mounts pwd
#   ai <name> <dir>             - create/attach to docker-ai-<name>, mounts dir
#   ai <name> <dir1> <dir2>...  - same, mounts multiple dirs; cwd is dir1
#   ai --no-state <name>        - same, but omits ai state mounts
#   ai --no-gradle <name>       - same, but omits gradle state mounts
#   ai -e VAR <name>            - same, expose environment variable VAR to the container
#   ai -p 8080:8080 <name>      - same, expose port mapping to the container
ai() {
  # prefer podman, fall back to docker
  local runtime
  if command -v podman &>/dev/null; then
    runtime=podman
  elif command -v docker &>/dev/null; then
    runtime=docker
  else
    echo "Neither docker nor podman found" >&2
    return 1
  fi

  # parse flags
  local no_state=0 no_gradle=0
  local -a env_flags=() port_flags=()

  # parse flags
  while [[ "${1:-}" == --* || "${1:-}" == -e || "${1:-}" == -p ]]; do
    case "$1" in
      --no-state)  no_state=1;  shift ;;
      --no-gradle) no_gradle=1; shift ;;
      -e|--env)    env_flags+=(-e "$2"); shift 2 ;;
      --env=*)     env_flags+=(-e "${1#--env=}"); shift ;;
      -p|--port)   port_flags+=(-p "$2"); shift 2 ;;
      --port=*)    port_flags+=(-p "${1#--port=}"); shift ;;
      *)           break ;;
    esac
  done

  # normalize to a valid container name: lowercase, non-alnum → '-', collapse/trim dashes
  local name=""
  if [[ -n "${1:-}" ]]; then
    name=$(printf '%s' "$1" \
      | tr '[:upper:]' '[:lower:]' \
      | sed -e 's/[^a-z0-9_-]\{1,\}/-/g' -e 's/-\{2,\}/-/g' -e 's/^-*//' -e 's/-*$//')
    if [[ -z "$name" ]]; then
      echo "Invalid container name: $1" >&2
      return 1
    fi
  fi
  shift 2>/dev/null || true  # remaining args are dirs

  # collect dirs; default to pwd if none given
  local -a dirs=()
  for d in "$@"; do
    [[ "$d" = /* ]] && dirs+=("$d") || dirs+=("$PWD/$d")
  done
  if (( ${#dirs[@]} == 0 )); then
    dirs=("$PWD")
  fi

  # --userns=keep-id maps your host uid straight through inside the container
  # (batman uid == your uid), so bind mounts just work without chown tricks.
  # only podman supports this; docker gets no --userns flag.
  local -a userns_flags=()
  if [[ "$runtime" == "podman" ]]; then
    userns_flags=(--userns=keep-id)
  fi

  # amd gpu: /dev/kfd for rocm compute, /dev/dri for rendering
  local -a gpu_flags=()
  if [[ -e /dev/kfd ]] && [[ -e /dev/dri ]]; then
    gpu_flags=(--device /dev/kfd --device /dev/dri)
  fi
  # TODO nvidia

  # hardening defaults (drop linux capabilities and block privilege escalation)
  local -a security_flags=(--cap-drop=ALL --security-opt=no-new-privileges)

  # mount every requested dir; working dir is the first one
  local -a volumes=(-w "${dirs[1]}")
  for d in "${dirs[@]}"; do
    volumes+=(-v "${d}:${d}")
  done

  # host paths we bind mount must exist first: docker would create a missing one as an
  # empty root-owned directory (breaking file mounts with EISDIR), podman refuses to start.
  # dirs are created, files get a default where one makes sense, otherwise we bail.
  _ai_need_dir() {
    if [[ -e "$1" && ! -d "$1" ]]; then
      echo "ai: $1 should be a directory, but is a file" >&2; return 1
    fi
    mkdir -p "$1"
  }
  # usage: _ai_need_file <path> <description> <default-cmd...>
  # asks before running default-cmd, which writes the file when missing
  _ai_need_file() {
    local f="$1" desc="$2"; shift 2
    # an empty dir here is a leftover docker created for a missing file, remove it
    [[ -d "$f" ]] && rmdir "$f" 2>/dev/null
    if [[ -d "$f" ]]; then
      echo "ai: $f should be a file, but is a non-empty directory" >&2; return 1
    fi
    if [[ ! -e "$f" ]]; then
      local ok
      read -q "ok?ai: $f is missing, create it ($desc)? [y/N] " </dev/tty; echo >&2
      if [[ "$ok" != y ]]; then
        echo "ai: create $f and run again" >&2; return 1
      fi
      mkdir -p "${f:h}" && "$@" "$f" || { echo "ai: could not create $f" >&2; return 1; }
      echo "ai: created default $f" >&2
    fi
  }
  _ai_empty_json() { echo '{}' > "$1"; }
  _ai_copy_gitconfig() {
    if [[ ! -f "$HOME/.gitconfig" ]]; then
      echo "ai: missing $1, create it (e.g. with [user] name/email for commits in the container)" >&2
      return 1
    fi
    cp "$HOME/.gitconfig" "$1"
  }

  _ai_need_dir "$HOME/.m2" || return 1
  _ai_need_file "$HOME/.gitconfig.docker-ai" "copy of ~/.gitconfig" _ai_copy_gitconfig || return 1

  volumes+=(
    -v "$HOME/.m2:/home/batman/.m2"
    -v "$HOME/.gitconfig.docker-ai:/home/batman/.gitconfig.private:ro"
  )

  if (( !no_gradle )); then
    _ai_need_dir "$HOME/.gradle" || return 1
    volumes+=(
      -v "$HOME/.gradle:/home/batman/.gradle"
    )
  fi

  if (( !no_state )); then
    _ai_need_file "$HOME/.config/opencode/opencode.docker.json" "empty {}" _ai_empty_json || return 1
    _ai_need_file "$HOME/.claude.json" "empty file" touch || return 1
    local d
    for d in \
      "$HOME/.local/share/opencode" "$HOME/.local/state/opencode" \
      "$HOME/.ollama" \
      "$HOME/.claude" "$HOME/.config/claude" "$HOME/.local/state/claude" \
      "$HOME/.pi"; do
      _ai_need_dir "$d" || return 1
    done

    volumes+=(
      # opencode
      -v "$HOME/.local/share/opencode:/home/batman/.local/share/opencode"
      -v "$HOME/.local/state/opencode:/home/batman/.local/state/opencode"
      -v "$HOME/.config/opencode/opencode.docker.json:/home/batman/.config/opencode/opencode.json:ro"

      # ollama
      -v "$HOME/.ollama:/home/batman/.ollama"

      # claude: auth token, main state dir, config dir, history/state
      -v "$HOME/.claude.json:/home/batman/.claude.json"
      -v "$HOME/.claude:/home/batman/.claude"
      -v "$HOME/.config/claude:/home/batman/.config/claude"
      -v "$HOME/.local/state/claude:/home/batman/.local/state/claude"

      # pi: everything lives under ~/.pi/agent/ (sessions, auth, settings)
      -v "$HOME/.pi:/home/batman/.pi"
    )
  fi

  # named container: create or attach
  if [[ -n "$name" ]]; then
    local container="docker-ai-$name"
    if $runtime ps --format '{{.Names}}' | grep -qx "$container"; then
      $runtime exec -it "$container" tmux attach
    elif $runtime ps -a --format '{{.Names}}' | grep -qx "$container"; then
      $runtime start "$container" && $runtime exec -it "$container" tmux attach
    else
      echo "Starting $container mounting: ${dirs[*]} ($runtime)"
      $runtime run -dit --name "$container" \
        --add-host=host.docker.internal:host-gateway \
        "${userns_flags[@]}" "${gpu_flags[@]}" "${security_flags[@]}" \
        "${volumes[@]}" \
        "${env_flags[@]}" "${port_flags[@]}" \
        docker-ai bash -c "exec tmux"
      sleep 0.5
      $runtime exec -it "$container" tmux attach
    fi
    return
  fi

  # no args: pick from all docker-ai-* containers with fzf
  # adds Up sort-key, then removes it before fzf
  local selection
  selection=$($runtime ps -a --format '{{.Names}}\t{{.Status}}' \
    | grep '^docker-ai-' \
    | awk -F'\t' '{print ($2 ~ /^Up/ ? 0 : 1) "\t" $0}' \
    | sort -k1,1n \
    | cut -f2- \
    | fzf --height=40% --reverse --header="container  status") || return 0

  local container
  container=$(echo "$selection" | awk '{print $1}')

  if $runtime start "$container"; then
    $runtime exec -it "$container" tmux attach
  else
    echo "Failed to start $container ($runtime)" >&2
    return 1
  fi
}
