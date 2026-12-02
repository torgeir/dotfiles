# isolated ai environments
# usage:
#   podman build -t docker-ai . --no-cache
# or
#   docker build -t docker-ai . --no-cache
#
# testet on macos with docker running as root
# testet on nixos with rootless podman
FROM ubuntu:24.04


# no prompts during installation
ENV DEBIAN_FRONTEND=noninteractive

# c-x e in opencode
ENV EDITOR=nvim
ENV VISUAL=nvim
ENV GIT_EDITOR=nvim

# upgrade and install
RUN apt-get update && apt-get install -y --no-install-recommends \
    bat \
    btop \
    curl \
    fd-find \
    git \
    gpg \
    jq \
    neovim \
    ripgrep \
    zoxide \
    tmux \
    tree \
    unzip \
    vim \
    wget \
    zsh \
    zstd \
    pciutils \
    ca-certificates \
    openjdk-17-jdk \
    openjdk-21-jdk \
    python3 python3-pip python3-venv \
    locales \                       
    && locale-gen nb_NO.UTF-8 \
    && ln -s /usr/bin/fdfind /usr/local/bin/fd \
    && ln -s /usr/bin/batcat /usr/local/bin/bat \
    && mkdir -p /etc/apt/keyrings && \
      curl -fsSL https://raw.githubusercontent.com/eza-community/eza/main/deb.asc \
        | gpg --dearmor -o /etc/apt/keyrings/gierens.gpg && \
      echo "deb [signed-by=/etc/apt/keyrings/gierens.gpg] https://deb.gierens.de stable main" \
        > /etc/apt/sources.list.d/gierens.list && \
    # gh, per https://github.com/cli/cli/blob/trunk/docs/install_linux.md
    out=$(mktemp) && wget -nv -O$out https://cli.github.com/packages/githubcli-archive-keyring.gpg && \
      cat $out > /etc/apt/keyrings/githubcli-archive-keyring.gpg && rm $out && \
      chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg && \
      mkdir -p -m 755 /etc/apt/sources.list.d && \
      echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list && \
    apt-get update && apt-get install -y eza gh \
    && rm -rf /var/lib/apt/lists/*

# æøå
ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8

# yq and fzf, downloaded at the same time. fzf is the latest release, ubuntu's
# is too old for fzf --zsh. fzf-tmux isn't in the release archive, but c-t in
# tmux runs it, as fzfrc sets FZF_TMUX_OPTS
RUN arch=$(dpkg --print-architecture) \
    && { curl -fsSL "https://github.com/mikefarah/yq/releases/latest/download/yq_linux_$arch" -o /usr/local/bin/yq \
         && chmod +x /usr/local/bin/yq & } \
    && yq=$! \
    && version=$(curl -fsSL https://api.github.com/repos/junegunn/fzf/releases/latest | jq -r .tag_name) \
    && curl -fsSL "https://github.com/junegunn/fzf/releases/download/${version}/fzf-${version#v}-linux_$arch.tar.gz" \
      | tar -xz -C /usr/local/bin fzf \
    && curl -fsSL "https://raw.githubusercontent.com/junegunn/fzf/${version}/bin/fzf-tmux" -o /usr/local/bin/fzf-tmux \
    && chmod +x /usr/local/bin/fzf-tmux \
    && wait $yq

# java
ENV JAVA_HOME=/usr/lib/jvm/java-21-openjdk-arm64
ENV PATH="$JAVA_HOME/bin:$PATH"

# ollama pull qwen3.6:35b-mlx
# RUN curl -fsSL https://ollama.com/install.sh | sh

# non root user
RUN userdel -r ubuntu \
    && useradd --uid 1000 --create-home --shell /bin/zsh batman \
    && groupadd -r render \
    && usermod -aG video,render batman
ENV PATH="/home/batman/.local/bin:$PATH"
# installed in the ai step below. zsh doesn't read the lines their installers
# add to .bashrc and .profile, and zshrc only loads nvm when nvm is run
ENV PATH="/home/batman/.nvm/default/bin:/home/batman/.bun/bin:/home/batman/.opencode/bin:$PATH"

USER batman
WORKDIR /home/batman

# conf
# zshrc reads aliases from ~/.config/dotfiles, zsh/install.sh clones the zsh plugins
RUN git clone https://github.com/torgeir/dotfiles .config/dotfiles && \
    cd .config/dotfiles && \
    ./link-in-home.sh && \
    ./zsh/install.sh && \
    echo 'source $HOME/.config/dotfiles/source/aliases' >> /home/batman/.bashrc

# batman ownership of folders we later mount using -v
RUN mkdir -p /home/batman/.local/state && \
    mkdir -p /home/batman/.local/share && \
    mkdir -p /home/batman/.config && \
    mkdir -p /home/batman/.config/opencode && \
    mkdir -p /home/batman/.ollama && \
    mkdir -p /home/batman/.pi && \
    mkdir -p /home/batman/.claude && \
    mkdir -p /home/batman/.m2 && \
    mkdir -p /home/batman/.gradle

# ai: node, bun and opencode install at the same time. each job logs to its
# own file, printed only when it fails. the step fails if any job fails.
# ~/.nvm/default points at node 24, so it can go on PATH above
RUN job() { bash -o pipefail -c "$2" > "/tmp/job-$1.log" 2>&1 \
      && echo "installed $1" \
      || { echo "failed $1:"; cat "/tmp/job-$1.log"; return 1; }; }; \
    job node 'curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.4/install.sh | bash \
      && . ~/.nvm/nvm.sh \
      && nvm install 24 \
      && nvm alias default 24 \
      && ln -sfn "$NVM_DIR/versions/node/$(nvm version default)" "$NVM_DIR/default" \
      && npm install -g pnpm@latest-11' & node=$!; \
    job bun 'curl -fsSL https://bun.com/install | bash' & bun=$!; \
    job opencode 'curl -fsSL https://opencode.ai/v2/install | bash' & opencode=$!; \
    job pi 'CI=true curl -fsSL https://pi.dev/install.sh | sh' & pi=$! \
    failed=0; \
    for pid in $node $bun $opencode; do wait $pid || failed=1; done; \
    rm -f /tmp/job-*.log; \
    exit $failed
    # job claude 'curl -fsSL https://claude.ai/install.sh | bash' & claude=$!;
    # job copilot 'npm install -g @github/copilot' (after node, so in the node job)

# startup
CMD ["/bin/bash"]
