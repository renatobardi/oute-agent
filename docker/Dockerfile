# syntax=docker/dockerfile:1.7
# Oute Agent runtime — multi-arch (linux/arm64 primário, linux/amd64 opcional)
FROM ubuntu:26.04

ARG TARGETARCH
ARG NODE_MAJOR=26
# bw >= 2026.9.0 pede Vaultwarden >= 1.37.4 (user-key-id, dani-garcia/vaultwarden#7693); o pin explícito fica (#7)
ARG BW_CLI_VERSION=2026.11.2
ARG OUTE_USER=oute
# uid/gid próprios do container (lab#181): não coincidem com nenhum usuário do host (ubuntu=1001, oute-ops=992).
# Fixo em todos os hosts -> a mesma imagem do ghcr serve no oute-server e no Mac (#3), sem rebuild por uid.
ARG OUTE_UID=10001

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    TZ=America/Sao_Paulo \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    npm_config_update_notifier=false \
    npm_config_fund=false

# dieta (#11), só cortes seguros: dpkg não instala man/doc/info nem traduções além de en/pt
# (copyright é mantido por licença). Vale pra todo apt-get daqui pra frente.
RUN printf '%s\n' \
      'path-exclude=/usr/share/man/*' 'path-exclude=/usr/share/info/*' \
      'path-exclude=/usr/share/doc/*' 'path-include=/usr/share/doc/*/copyright' \
      'path-exclude=/usr/share/locale/*' 'path-include=/usr/share/locale/en*' 'path-include=/usr/share/locale/pt*' \
      'path-include=/usr/share/locale/locale.alias' \
      > /etc/dpkg/dpkg.cfg.d/01-oute-slim

# --- base + ferramentas ------------------------------------------------------
RUN apt-get update && apt-get install -y --no-install-recommends \
      ca-certificates curl wget gnupg git openssh-server sudo \
      build-essential pkg-config libssl-dev \
      python3 python3-pip python3-venv python3-tomlkit pipx \
      jq ripgrep fd-find fzf unzip zip tmux vim less htop tzdata locales \
      fuse3 \
    && rm -rf /var/lib/apt/lists/* \
    && sed -i 's/^# *\(en_US.UTF-8\|pt_BR.UTF-8\)/\1/' /etc/locale.gen && locale-gen

# Node (agentes npm: claude-code, codex, firebase-tools, bitwarden cli)
RUN curl -fsSL https://deb.nodesource.com/setup_${NODE_MAJOR}.x | bash - \
    && apt-get install -y nodejs && rm -rf /var/lib/apt/lists/*

# --- usuário -----------------------------------------------------------------
RUN userdel -r ubuntu 2>/dev/null || true \
    && groupadd -g ${OUTE_UID} ${OUTE_USER} \
    && useradd -m -u ${OUTE_UID} -g ${OUTE_UID} -s /bin/bash -p "*" ${OUTE_USER} \
    && echo "${OUTE_USER} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${OUTE_USER} \
    && mkdir -p /workspace /data/shared /data/ai-memory /data/agent-studio /run/sshd \
    && chown -R ${OUTE_USER}:${OUTE_USER} /workspace /data

# --- agentes e CLIs (npm) ----------------------------------------------------
RUN --mount=type=cache,target=/root/.npm \
    npm install -g --no-fund --no-audit \
      firebase-tools \
      @bitwarden/cli@${BW_CLI_VERSION}
# claude/codex (#195): só uma cópia de reserva, fora do PATH. Cada agente vai para o home (oute-agents-install, na
# subida) e se atualiza sozinho lá; o shim usa esta cópia enquanto isso não acontece.
# Versões fixas (#200) e sha256 publicados pelos fornecedores (#199, ADR-01); conferir na release
# (oute-aidlc-ship-release, `scripts/agent-pins`):
# - CLAUDE_CODE_SHA256_*: `checksum` do binário no manifest.json da versão (downloads.claude.ai), que é o mesmo binário
#   do pacote npm por plataforma; o build confere o bin/claude.exe. O oute-agents-install instala o claude no home a
#   partir desta cópia (`claude install`).
# - CODEX_INSTALLER_SHA256: `digest` do asset install.sh da release rust-v<versão> do openai/codex. O oute-agents-install
#   baixa esse instalador e confere antes de rodar.
ARG CLAUDE_CODE_VERSION=2.1.332
ARG CLAUDE_CODE_SHA256_ARM64=50c305fcb8912851ce774429131d94ed6f84edbe3d8d0ed7a59dade5d893acc0
ARG CLAUDE_CODE_SHA256_AMD64=a2df1f41bb00250992926420d0063f89b127cb81abdd284dbefb80c50ff1d026
ARG CODEX_VERSION=0.177.4
ARG CODEX_INSTALLER_SHA256=a1b306ce2341477eb7d1394055936020e2e1e2889ef02381b2265b57b37b991d
# pi (#919): só uso manual, só a cópia da imagem (o shim não usa um pi do home); versão fixa, sem instalador no home.
# O modelo vem do llm-proxy-pi (provider `oute`, ~/.pi/agent/models.json do entrypoint).
ARG PI_VERSION=1.10.0
RUN --mount=type=cache,target=/root/.npm \
    npm install -g --prefix /opt/oute/agents --no-fund --no-audit \
      "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
      "@openai/codex@${CODEX_VERSION}" \
      "@earendil-works/pi-coding-agent@${PI_VERSION}" \
    && case "$TARGETARCH" in \
         arm64) sum="$CLAUDE_CODE_SHA256_ARM64" ;; \
         amd64) sum="$CLAUDE_CODE_SHA256_AMD64" ;; \
         *) echo "TARGETARCH sem sha256 do claude: $TARGETARCH" >&2; exit 1 ;; \
       esac \
    && echo "$sum  /opt/oute/agents/lib/node_modules/@anthropic-ai/claude-code/bin/claude.exe" | sha256sum -c -

# --- binários ----------------------------------------------------------------
# Binários de terceiros (#923): versão e sha256 fixos por arch, sem `curl | sh`. sha256 = `digest` do asset na release do
# GitHub (herdr, rclone, gh, uv) ou calculado sobre o arquivo versionado do fornecedor (aws, gcloud: não publicam sha256).
# Conferir e atualizar na release com `scripts/pins-check`.
# uv (python tooling)
ARG UV_VERSION=0.13.15
ARG UV_SHA256_ARM64=9c7ffc5ef480251577f6388ef1c09b5d717a61df5b23bdbd03ebf63ee9102767
ARG UV_SHA256_AMD64=0bfe1e1319fcf977189b2cae1e39de6525f9412714a580b5c6d209d03e7dceab
RUN case "$TARGETARCH" in \
      arm64) arch=aarch64; sum="$UV_SHA256_ARM64" ;; \
      amd64) arch=x86_64; sum="$UV_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do uv: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --proto '=https' -o /tmp/uv.tar.gz \
         "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/uv-${arch}-unknown-linux-gnu.tar.gz" \
    && echo "$sum  /tmp/uv.tar.gz" | sha256sum -c - \
    && d="uv-${arch}-unknown-linux-gnu" \
    && tar -xzf /tmp/uv.tar.gz -C /usr/local/bin --strip-components=1 "${d}/uv" "${d}/uvx" \
    && rm -f /tmp/uv.tar.gz && uv --version
# herdr (o binário da release que o herdr.dev/latest.json aponta)
ARG HERDR_VERSION=0.9.5
ARG HERDR_SHA256_ARM64=17d7536f2da50859523680ef279dffcac8e4a235f4e46fe8da6c2ec44141897c
ARG HERDR_SHA256_AMD64=14d9e8bc8b4a9e0118d77c32266f76d461f09b40342eb23752960bd89f59929d
RUN case "$TARGETARCH" in \
      arm64) arch=aarch64; sum="$HERDR_SHA256_ARM64" ;; \
      amd64) arch=x86_64; sum="$HERDR_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do herdr: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --proto '=https' -o /tmp/herdr \
         "https://github.com/herdrdev/herdr/releases/download/v${HERDR_VERSION}/herdr-linux-${arch}" \
    && echo "$sum  /tmp/herdr" | sha256sum -c - \
    && install -m 0755 /tmp/herdr /usr/local/bin/herdr && rm -f /tmp/herdr
# rclone
ARG RCLONE_VERSION=1.76.1
ARG RCLONE_SHA256_ARM64=3eef4b7ed3f71f9d8c37ab63939caafb35f61441819bb91c53b4ce5c1181c698
ARG RCLONE_SHA256_AMD64=76e009a1d5d9325eeec3f9e0f6140c48f7b06a8cc66cec4d8ce8f1024ffa6c31
RUN case "$TARGETARCH" in \
      arm64) sum="$RCLONE_SHA256_ARM64" ;; \
      amd64) sum="$RCLONE_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do rclone: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && d="rclone-v${RCLONE_VERSION}-linux-${TARGETARCH}" \
    && curl -fsSL --proto '=https' -o /tmp/rclone.zip \
         "https://github.com/rclone/rclone/releases/download/v${RCLONE_VERSION}/${d}.zip" \
    && echo "$sum  /tmp/rclone.zip" | sha256sum -c - \
    && unzip -q /tmp/rclone.zip -d /tmp && install -m 0755 "/tmp/${d}/rclone" /usr/local/bin/rclone \
    && rm -rf /tmp/rclone.zip "/tmp/${d:?}"
# gh
ARG GH_VERSION=2.107.0
ARG GH_SHA256_ARM64=2aa49071b5cc4665ae6f3af7d513f874fa9a648daf0aa4107f0630444ffbca1f
ARG GH_SHA256_AMD64=3ff57ee1d323cf8ccb836f8fa4e59b9490aec0ebf596478e90f2ddd796bbb270
RUN case "$TARGETARCH" in \
      arm64) sum="$GH_SHA256_ARM64" ;; \
      amd64) sum="$GH_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do gh: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && d="gh_${GH_VERSION}_linux_${TARGETARCH}" \
    && curl -fsSL --proto '=https' -o /tmp/gh.tar.gz \
         "https://github.com/cli/cli/releases/download/v${GH_VERSION}/${d}.tar.gz" \
    && echo "$sum  /tmp/gh.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/gh.tar.gz -C /tmp && install -m 0755 "/tmp/${d}/bin/gh" /usr/local/bin/gh \
    && rm -rf /tmp/gh.tar.gz "/tmp/${d:?}"
# aws cli v2 (o zip versionado; a AWS não publica sha256, o pin é o sha256 calculado sobre ele)
ARG AWS_CLI_VERSION=2.43.7
ARG AWS_CLI_SHA256_ARM64=823285d1dfb9ed0f1df8a5ac28591a58d574fbf4680df53d74452e9a44937557
ARG AWS_CLI_SHA256_AMD64=392c068dbe744158b8d78b799d45ce2cab314718a59c52ca87f1a023351260c7
RUN case "$TARGETARCH" in \
      arm64) arch=aarch64; sum="$AWS_CLI_SHA256_ARM64" ;; \
      amd64) arch=x86_64; sum="$AWS_CLI_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do aws cli: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --proto '=https' -o /tmp/awscli.zip \
         "https://awscli.amazonaws.com/awscli-exe-linux-${arch}-${AWS_CLI_VERSION}.zip" \
    && echo "$sum  /tmp/awscli.zip" | sha256sum -c - \
    && unzip -q /tmp/awscli.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/awscli.zip \
    && rm -rf /usr/local/aws-cli/v2/*/dist/awscli/examples
# gcloud (o tarball versionado; sha256 calculado sobre ele)
ARG GCLOUD_VERSION=595.0.0
ARG GCLOUD_SHA256_ARM64=3b18e6179c79ec5b29b8adc4b8b4084f80c2d59cdd2d438bcc3cd0f960808895
ARG GCLOUD_SHA256_AMD64=74261a128caf8741c2b6aefff463cc452d2d39c0ece612b8d105a50526853134
RUN case "$TARGETARCH" in \
      arm64) arch=arm; sum="$GCLOUD_SHA256_ARM64" ;; \
      amd64) arch=x86_64; sum="$GCLOUD_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do gcloud: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --proto '=https' -o /tmp/gcloud.tar.gz \
         "https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-${GCLOUD_VERSION}-linux-${arch}.tar.gz" \
    && echo "$sum  /tmp/gcloud.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/gcloud.tar.gz -C /opt && rm -f /tmp/gcloud.tar.gz \
    && /opt/google-cloud-sdk/install.sh --quiet --usage-reporting=false --path-update=false \
    && ln -s /opt/google-cloud-sdk/bin/gcloud /usr/local/bin/gcloud \
    && ln -s /opt/google-cloud-sdk/bin/gsutil /usr/local/bin/gsutil \
    && rm -rf /opt/google-cloud-sdk/.install/.backup
# screenshot de UI e leitura de PDF (#472): Firefox ESR com versão e sha256 fixos (SHA256SUMS da release em
# ftp.mozilla.org; conferir na release junto dos outros pins) + libs de execução + poppler-utils (pdftotext/pdftoppm).
# O chromium do Ubuntu (24.04 e 26.04) é um shim de snap, e o Chrome for Testing não publica linux-arm64: por isso o Firefox.
ARG FIREFOX_VERSION=140.17.0esr
ARG FIREFOX_SHA256_ARM64=dd579f48405a7065f0f643ddb71a8de0f48a9d984c2783dee2ca173081850084
ARG FIREFOX_SHA256_AMD64=86d049070ad80b74d8e674793e22d28923b4a7a1da06b4d65402f91c67a10314
RUN apt-get update && apt-get install -y --no-install-recommends \
      fonts-dejavu-core fonts-liberation libasound2t64 libdbus-glib-1-2 \
      libgtk-3-0t64 libpci3 libx11-xcb1 libxcomposite1 \
      libxcursor1 libxdamage1 libxi6 libxrandr2 \
      libxt6t64 libxtst6 poppler-utils xz-utils \
    && rm -rf /var/lib/apt/lists/* \
    && case "$TARGETARCH" in \
         arm64) arch=aarch64; sum="$FIREFOX_SHA256_ARM64" ;; \
         amd64) arch=x86_64; sum="$FIREFOX_SHA256_AMD64" ;; \
         *) echo "TARGETARCH sem sha256 do firefox: $TARGETARCH" >&2; exit 1 ;; \
       esac \
    && curl -fsSL --proto '=https' -o /tmp/firefox.tar.xz \
         "https://ftp.mozilla.org/pub/firefox/releases/${FIREFOX_VERSION}/linux-${arch}/en-US/firefox-${FIREFOX_VERSION}.tar.xz" \
    && echo "$sum  /tmp/firefox.tar.xz" | sha256sum -c - \
    && mkdir -p /opt/oute && tar -xJf /tmp/firefox.tar.xz -C /opt/oute && rm -f /tmp/firefox.tar.xz \
    && /opt/oute/firefox/firefox --version
# Go e Postgres para os repos em Go (#961): o auditor e o worker baixavam o Go (go.dev) e um Postgres embutido (npm) a
# cada sessão, 3 a 4 min por auditoria. O Go do Ubuntu só faz o bootstrap: GOTOOLCHAIN=auto no go.env do GOROOT (o
# pacote vem com `local`; o go.env vale também nas sessões do ssh) baixa a versão do go.mod do repo pelo proxy do Go,
# conferida pelo sumdb, para o ~/go do volume oute-home. Postgres: os binários do servidor (initdb, pg_ctl, postgres)
# no PATH, para o teste subir o próprio banco; nenhum serviço sobe.
RUN apt-get update && apt-get install -y --no-install-recommends golang-go postgresql \
    && rm -rf /var/lib/apt/lists/* \
    && goenv="$(go env GOROOT)/go.env" && sed -i '/^GOTOOLCHAIN=/d' "$goenv" && echo 'GOTOOLCHAIN=auto' >> "$goenv" \
    && pgbin="$(ls -d /usr/lib/postgresql/*/bin | sort -V | tail -1)" \
    && for b in initdb pg_ctl postgres; do ln -sf "$pgbin/$b" "/usr/local/bin/$b"; done \
    && go version && initdb --version
# oci cli (versão fixa; o pipx não confere hash)
ARG OCI_CLI_VERSION=3.98.0
RUN --mount=type=cache,target=/root/.cache \
    pipx install --global "oci-cli==${OCI_CLI_VERSION}" 2>/dev/null \
    || PIPX_HOME=/opt/pipx PIPX_BIN_DIR=/usr/local/bin pipx install "oci-cli==${OCI_CLI_VERSION}"
# ai-memory (Akita) — binário da release, versão fixa (igual à imagem do servidor no compose)
# sha256 = `digest` do asset na release (o mesmo valor da tabela "Checksums" das notas da release) (#922)
ARG AI_MEMORY_VERSION=3.7.5
ARG AI_MEMORY_SHA256_ARM64=5e934d18dcabdb996cca7b9f98315fff97656522d7ee297b00af0a0287294b97
ARG AI_MEMORY_SHA256_AMD64=e9579b045c90376efa853b06ee4619894d428e2bde7f09e83af898651356d77a
RUN case "$TARGETARCH" in \
      arm64) arch=aarch64; sum="$AI_MEMORY_SHA256_ARM64" ;; \
      amd64) arch=x86_64; sum="$AI_MEMORY_SHA256_AMD64" ;; \
      *) echo "TARGETARCH sem sha256 do ai-memory: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && curl -fsSL --proto '=https' -o /tmp/ai-memory.tar.gz \
         "https://github.com/akitaonrails/ai-memory/releases/download/v${AI_MEMORY_VERSION}/ai-memory-linux-${arch}.tar.gz" \
    && echo "$sum  /tmp/ai-memory.tar.gz" | sha256sum -c - \
    && tar -xzf /tmp/ai-memory.tar.gz -C /usr/local/bin ./ai-memory && chmod +x /usr/local/bin/ai-memory \
    && rm -f /tmp/ai-memory.tar.gz && ai-memory --version

# agent-studio (ADR-08, #185): ingestão OTLP -> DuckDB; serviço próprio no compose, só no oute-server.
# venv isolado, dependências fixadas por hash (requirements.txt gerado do requirements.in pelo uv), só wheels
# (nenhum setup.py roda no build)
COPY docker/agent-studio/requirements.txt /opt/agent-studio/requirements.txt
RUN uv venv /opt/agent-studio/venv --python /usr/bin/python3 \
    && uv pip install --no-cache --only-binary :all: --python /opt/agent-studio/venv/bin/python --require-hashes -r /opt/agent-studio/requirements.txt
COPY docker/agent-studio/agent_studio /opt/agent-studio/app/agent_studio

# --- ssh ---------------------------------------------------------------------
COPY config/ssh/sshd_config /etc/ssh/sshd_config

# --- entrypoint --------------------------------------------------------------
COPY docker/entrypoint.sh /usr/local/bin/entrypoint.sh
COPY docker/codex_config.py /usr/local/lib/oute/codex_config.py
# addons (ADR-06): o entrypoint linka as skills do mount read-only /opt/oute/addons nas pastas dos agentes
COPY docker/addons-link /usr/local/lib/oute/addons-link
COPY scripts/oute-secrets.sh /usr/local/bin/oute-secrets
# canal de aprovação: o agente propõe, o humano aprova no host (`oute approve`)
COPY docker/oute-propose docker/oute-inbox /usr/local/bin/
# contrato de deploy do modo dark (#843, ADR-10): o `dark_prereqs` do oute-swarm valida o .oute/deploy.toml com ele; é o mesmo arquivo do `oute deploy-contract` do host
COPY scripts/deploy-contract /usr/local/bin/oute-deploy-contract
# eventos operacionais do swarm e do canal (ADR-04, #124): emissor único, python3 stdlib, ao bucket e ao agent-studio (ADR-08)
COPY docker/oute-emit /usr/local/bin/
# proxy do LLM do ai-memory (#459, ADR-08): python3 stdlib, serviço llm-proxy do compose; consumo ao collector
COPY docker/oute-llm-proxy /usr/local/bin/
# agentes no home pelo instalador oficial de cada um (#195)
COPY docker/oute-agents-install /usr/local/bin/
COPY docker/agent-notes.md /usr/local/lib/oute/agent-notes.md
# uma sessão de agente = uma worktree + um branch (oute-task; wrapper interativo de claude/codex)
COPY docker/oute-task /usr/local/bin/
# seletor de modelo por sessão (ADR-02, #219): python3 stdlib; a tabela vem do mount /opt/oute/select (config/select)
COPY docker/oute-select /usr/local/bin/
# leitura do SonarCloud (#226): bash + curl + jq, só GET; o token vem do agent_env (SONAR_TOKEN)
COPY docker/oute-sonar /usr/local/bin/
# cota das assinaturas Claude e Codex (#346): bash + curl + jq, só GET, nunca escreve nem renova credencial
COPY docker/oute-quota /usr/local/bin/
# captura parcial do ai-memory (#725): python3 stdlib, só GET no servidor do ai-memory; métricas pelo oute-emit
COPY docker/oute-doctor /usr/local/bin/
# screenshot de UI (#472): bash; o Firefox fica em /opt/oute/firefox
COPY docker/oute-shot /usr/local/bin/
# conferência de referência de um texto (#485): python3 stdlib, só `gh api` (GET) e `git`
COPY docker/oute-refcheck /usr/local/bin/
# regressão dos agentes, nível 1 (#366): bash + jq, tarefas headless em Haiku; as tarefas ficam em /usr/local/lib/oute/regression
COPY docker/oute-regression /usr/local/bin/
COPY docker/regression/ /usr/local/lib/oute/regression/
# sessões paralelas coordenadas (oute-swarm; prompts do dispatcher e das sessões)
COPY docker/oute-swarm /usr/local/bin/
# plugin herdr oute.rodada (#722, protótipo): ligado pelo entrypoint com `herdr plugin link`; lê o disco da rodada, o oute-quota e o agent-studio
COPY docker/herdr-plugins/ /usr/local/lib/oute/herdr-plugins/
COPY docker/swarm.md docker/swarm-worker.md docker/step-review.md /usr/local/lib/oute/
COPY docker/swarm/ /usr/local/lib/oute/swarm/
# guia de comandos: `oute help` no container (o mesmo arquivo que o `oute help` do host)
COPY docker/comandos.md /usr/local/lib/oute/comandos.md
COPY docker/oute-container /usr/local/bin/oute
COPY docker/agent-wrap.sh /usr/local/lib/oute/agent-wrap.sh
COPY docker/shims/oute-agent-shim /usr/local/lib/oute/shims/oute-agent-shim
# trava do `gh pr merge` de PR de rodada aberta (#538) e a do pkill/killall (hook do Claude + regras do Codex)
COPY docker/shims/gh /usr/local/lib/oute/shims/gh
COPY docker/oute-guard-kill docker/codex-kill.rules /usr/local/lib/oute/
# trava do `git` no checkout principal de /workspace/<repo>: checkout, switch, commit, merge e rebase recusados (#651)
COPY docker/shims/git /usr/local/lib/oute/shims/git
# `pi` (#919): o shim abre só a cópia da imagem (/opt/oute/agents), mesmo com um binário antigo em ~/.local/bin
WORKDIR /usr/local/lib/oute/shims
RUN chmod 755 oute-agent-shim gh git && chmod 755 /usr/local/lib/oute/oute-guard-kill \
    && for a in claude codex pi; do ln -sf oute-agent-shim "$a"; done \
    && chmod +x /usr/local/lib/oute/addons-link /usr/local/bin/entrypoint.sh /usr/local/bin/oute-secrets \
      /usr/local/bin/oute-propose /usr/local/bin/oute-inbox /usr/local/bin/oute-emit /usr/local/bin/oute-agents-install \
      /usr/local/bin/oute-task /usr/local/bin/oute-select /usr/local/bin/oute-sonar /usr/local/bin/oute-quota /usr/local/bin/oute-regression \
      /usr/local/bin/oute-shot /usr/local/bin/oute-refcheck /usr/local/bin/oute-swarm /usr/local/bin/oute /usr/local/bin/oute-doctor

USER ${OUTE_USER}
WORKDIR /workspace
ENV HOME=/home/${OUTE_USER} \
    PATH=/usr/local/lib/oute/shims:/home/${OUTE_USER}/.local/bin:$PATH \
    AI_MEMORY_DATA_DIR=/data/ai-memory \
    OUTE_CODEX_VERSION=${CODEX_VERSION} \
    OUTE_CODEX_INSTALLER_SHA256=${CODEX_INSTALLER_SHA256}

# ARG da versão só aqui no fim: ARG declarado antes de um RUN vira env dele e o bump de versão
# invalidava o cache de todos os passos pesados (release = rebuild completo de ~7 min)
ARG OUTE_VERSION=0.0.0-dev
LABEL org.opencontainers.image.title="oute-agent" \
      org.opencontainers.image.version="${OUTE_VERSION}" \
      org.opencontainers.image.source="https://github.com/renatobardi/oute-agent" \
      org.opencontainers.image.licenses="MIT"
ENV OUTE_VERSION=${OUTE_VERSION}

EXPOSE 2222
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
CMD ["serve"]
