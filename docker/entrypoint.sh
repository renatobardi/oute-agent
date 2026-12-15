#!/usr/bin/env bash
# Oute Agent — entrypoint
# serve: segredos (Vaultwarden) -> integrações -> ai-memory hooks -> sshd + herdr server
set -euo pipefail

log() { printf '[oute] %s\n' "$*" >&2; }

MODE="${1:-serve}"

# ---------------------------------------------------------------- 1. segredos
# Vaultwarden é mandatório, mas quem fala com ele é o HOST (`oute up`). O container recebe só os valores
# da pasta oute-agent em /run/secrets/agent_env — nenhum acesso ao cofre (#6: agentes em yolo + injeção de
# prompt não podem ler segredos de outros projetos nem do oute-admin).
SECRETS_FILE=/run/secrets/agent_env
if [[ "$MODE" == "serve" ]]; then
  [[ -s "$SECRETS_FILE" ]] || { log "FALHA: $SECRETS_FILE ausente (rode ./scripts/oute up no host)"; exit 1; }
  # o arquivo é 0600 do usuário do host e o container tem uid próprio (lab#181): lê via sudo, uma vez
  secrets="$(cat "$SECRETS_FILE" 2>/dev/null || sudo cat "$SECRETS_FILE")" \
    || { log "FALHA: não consegui ler $SECRETS_FILE"; exit 1; }
  # só linhas `export NOME=...` (formato do oute-secrets export); qualquer outra coisa é recusada
  if grep -qvE '^export [A-Za-z_][A-Za-z0-9_]*=' <<<"$secrets"; then
    log "FALHA: $SECRETS_FILE com formato inesperado"; exit 1
  fi
  # shellcheck disable=SC1090
  . <(printf '%s\n' "$secrets")
  log "segredos carregados ($(grep -c . <<<"$secrets") variáveis da pasta oute-agent)"
  unset secrets
  # resíduo das versões <= 0.6.x: sessão/estado do bw no volume home
  rm -rf "$HOME/.oute/bw_session" "$HOME/.config/Bitwarden CLI" 2>/dev/null || true
fi

# ---------------------------------------------------------------- 2. integrações
setup_integrations() {
  mkdir -p "$HOME/.config" "$HOME/.ssh" "$HOME/.oci" "$HOME/.aws" "$HOME/.config/gcloud"

  # GitHub
  if [[ -n "${GH_TOKEN:-}" ]]; then
    printf '%s' "$GH_TOKEN" | gh auth login --with-token 2>/dev/null || true
    gh auth setup-git 2>/dev/null || true
    # explícito: com GH_TOKEN no ambiente o `gh auth login/setup-git` pode não gravar o helper, e aí o git pede
    # usuário/senha no terminal. O helper do gh lê o GH_TOKEN do ambiente.
    git config --global --replace-all credential.https://github.com.helper ''
    git config --global --add credential.https://github.com.helper '!gh auth git-credential'
    git config --global --replace-all credential.https://gist.github.com.helper ''
    git config --global --add credential.https://gist.github.com.helper '!gh auth git-credential'
    git config --global user.name  "${GIT_USER_NAME:-Renato Bardi}"
    git config --global user.email "${GIT_USER_EMAIL:-renato.bardi@outlook.com}"
  fi

  # Oracle Cloud
  if [[ -n "${OCI_KEY_PEM:-}" ]]; then
    # PEM colado em custom field do Vaultwarden perde as quebras de linha: reconstrói (64 col.);
    # só o trecho BEGIN..END (o PEM do console da OCI traz "OCI_API_KEY" depois do END)
    local flat kind body
    flat="$(tr '\r\n' '  ' <<<"$OCI_KEY_PEM")"
    kind="$(grep -oE 'BEGIN [A-Z ]*PRIVATE KEY' <<<"$flat" | head -1 | sed 's/^BEGIN //')"; kind="${kind:-PRIVATE KEY}"
    body="$(sed -E 's/.*-----BEGIN [A-Z ]+-----//; s/-----END [A-Z ]+-----.*//' <<<"$flat" | tr -d ' \t')"
    ( umask 077; printf -- '-----BEGIN %s-----\n%s\n-----END %s-----\nOCI_API_KEY\n' "$kind" "$(fold -w64 <<<"$body")" "$kind" > "$HOME/.oci/oci_api_key.pem" )
    cat > "$HOME/.oci/config" <<EOF
[DEFAULT]
user=${OCI_USER_OCID}
fingerprint=${OCI_FINGERPRINT}
tenancy=${OCI_TENANCY_OCID}
region=${OCI_REGION:-sa-saopaulo-1}
key_file=$HOME/.oci/oci_api_key.pem
EOF
    chmod 600 "$HOME/.oci/config"
  fi

  # OCI Object Storage (S3): remote "oci" do rclone só por env (item oci-storage do vault; ADR-03)
  if [[ -n "${OCI_S3_ACCESS_KEY:-}" ]]; then
    export RCLONE_CONFIG_OCI_TYPE=s3 RCLONE_CONFIG_OCI_PROVIDER=Other \
      RCLONE_CONFIG_OCI_ACCESS_KEY_ID="$OCI_S3_ACCESS_KEY" RCLONE_CONFIG_OCI_SECRET_ACCESS_KEY="$OCI_S3_SECRET_KEY" \
      RCLONE_CONFIG_OCI_ENDPOINT="$OCI_S3_ENDPOINT" RCLONE_CONFIG_OCI_REGION="$OCI_S3_REGION" \
      RCLONE_CONFIG_OCI_FORCE_PATH_STYLE=true RCLONE_CONFIG_OCI_NO_CHECK_BUCKET=true
  fi

  # AWS
  if [[ -n "${AWS_ACCESS_KEY_ID:-}" ]]; then
    cat > "$HOME/.aws/credentials" <<EOF
[default]
aws_access_key_id=${AWS_ACCESS_KEY_ID}
aws_secret_access_key=${AWS_SECRET_ACCESS_KEY}
EOF
    printf '[default]\nregion=%s\n' "${AWS_DEFAULT_REGION:-sa-east-1}" > "$HOME/.aws/config"
    chmod 600 "$HOME/.aws/credentials"
  fi

  # GCP + Firebase (service account JSON)
  if [[ -n "${GCP_SA_JSON:-}" ]]; then
    printf '%s' "$GCP_SA_JSON" > "$HOME/.config/gcloud/sa.json"; chmod 600 "$HOME/.config/gcloud/sa.json"
    export GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/gcloud/sa.json"
    gcloud auth activate-service-account --key-file="$GOOGLE_APPLICATION_CREDENTIALS" -q 2>/dev/null || true
  fi
  # firebase-tools usa GOOGLE_APPLICATION_CREDENTIALS ou FIREBASE_TOKEN
}

# ---------------------------------------------------------------- 3. agentes
# Pi (#919): o provider `openrouter` embutido do Pi com a URL trocada pela do llm-proxy-pi (a chave fica no proxy; o Pi
# manda uma fictícia). O catálogo do Pi segue valendo para esses modelos: contexto, saída máxima, raciocínio, custo e
# compat do OpenRouter (antes, com o provider próprio `oute`, todo modelo caía no padrão de 128k). No settings.json: o
# padrão = o primeiro de OUTE_PI_MODELS e `enabledModels` = a lista (ciclo do Ctrl+P). O provider `oute` da 0.8.16 sai.
# Edição estrutural (jq): o resto dos dois arquivos fica. Sem OUTE_PI_LLM_URL ou OUTE_PI_MODELS, não mexe em nada.
# tests/entrypoint-pi-config.test.sh extrai esta função e a roda num HOME temporário.
pi_config() {
  local dir="$HOME/.pi/agent" url="${OUTE_PI_LLM_URL:-}" models="${OUTE_PI_MODELS:-}" mj sj first
  if [[ -z "$url" || -z "$models" ]]; then
    log "pi: sem OUTE_PI_LLM_URL ou OUTE_PI_MODELS; ~/.pi/agent não tocado"
    return 0
  fi
  first="${models%%,*}"; first="${first// /}"
  mkdir -p "$dir"
  mj="$dir/models.json"; sj="$dir/settings.json"
  [[ -s "$mj" ]] || echo '{}' > "$mj"
  [[ -s "$sj" ]] || echo '{}' > "$sj"
  jq --arg url "$url" 'del(.providers.oute)
      | .providers.openrouter = ((.providers.openrouter // {}) + {baseUrl: $url, apiKey: "sem-chave-no-agent"})' \
    "$mj" > "$mj.tmp" && mv "$mj.tmp" "$mj" || { log "AVISO: falha ao gravar $mj"; return 0; }
  jq --arg m "$first" --arg models "$models" '. + {defaultProvider: "openrouter", defaultModel: $m,
      enabledModels: ($models | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0)))}' \
    "$sj" > "$sj.tmp" && mv "$sj.tmp" "$sj" || log "AVISO: falha ao gravar $sj"
  return 0
}

setup_agents() {
  # Agentes: Claude Code (principal) e Codex (reserva), os dois por assinatura (ADR-02); Pi só de uso manual, pelo
  # llm-proxy-pi (#919, ADR-02 adendo).
  pi_config

  # ai-memory: hooks + MCP em cada agente (idempotente)
  if command -v ai-memory >/dev/null; then
    local url="${AI_MEMORY_SERVER_URL:-http://ai-memory:49374}"
    local tok=(); [[ -n "${AI_MEMORY_AUTH_TOKEN:-}" ]] && tok=(--auth-token "$AI_MEMORY_AUTH_TOKEN")
    IFS=',' read -ra AGENTS <<< "${OUTE_AGENTS:-claude-code,codex,pi}"
    for a in "${AGENTS[@]}"; do
      # Claude: bridge stdio "session-aware" (manda o id da sessão em cada chamada MCP; servidor em auto_scope per_session)
      local sa=(); [[ "$a" == claude-code ]] && sa=(--session-aware)
      # Pi não tem config de MCP: a extensão que o install-hooks grava (~/.pi/agent/extensions/ai-memory-pi.ts) faz a
      # captura e a ponte para as ferramentas MCP do ai-memory
      [[ "$a" == pi ]] || ai-memory install-mcp --client "$a" --apply --server-url "$url/mcp" "${sa[@]}" "${tok[@]}" >/dev/null 2>&1 || log "ai-memory mcp: $a não suportado"
      # repo-root: projeto = repo principal (subdiretórios e git worktrees caem no mesmo projeto; ver estudo ai-memory × worktrees)
      ai-memory install-hooks --agent  "$a" --apply --server-url "$url" --project-strategy repo-root "${tok[@]}" >/dev/null 2>&1 || log "ai-memory hooks: $a não suportado"
    done
  fi

  # Codex: sandbox_mode + [otel] mesclados de forma ESTRUTURAL (tomlkit), preservando o que o ai-memory
  # escreve (mcp_servers). Antes era sed entre marcadores e apagava a seção do ai-memory (0.5.3–0.5.7).
  mkdir -p "$HOME/.codex"
  python3 /usr/local/lib/oute/codex_config.py "$HOME/.codex/config.toml" "${OUTE_HOST:-${OUTE_HOSTNAME:-oute}}" "${OUTE_AGENT_YOLO:-1}" \
    || log "AVISO: falha ao mesclar ~/.codex/config.toml"
  # Claude Code yolo (ADR-01): sem prompts de permissão DENTRO do container (fronteira = container).
  # Merge via jq: preserva hooks do ai-memory e o resto do settings.json. OUTE_AGENT_YOLO=0 desliga.
  mkdir -p "$HOME/.claude"; local cs="$HOME/.claude/settings.json"; [[ -s "$cs" ]] || echo '{}' > "$cs"
  if [[ "${OUTE_AGENT_YOLO:-1}" == 1 ]]; then
    jq '.permissions = ((.permissions // {}) + {defaultMode:"bypassPermissions"}) | .skipDangerousModePermissionPrompt = true' "$cs" > "$cs.tmp"
  else
    jq 'del(.permissions.defaultMode) | del(.skipDangerousModePermissionPrompt)' "$cs" > "$cs.tmp"
  fi
  mv "$cs.tmp" "$cs"
  # trava de processo por nome (#538): pkill/killall digitados pelo agente são recusados (as sessões do container são o
  # mesmo usuário). Claude: hook PreToolUse (Bash) no settings.json, via jq, uma entrada só (idempotente). Codex: arquivo de
  # regras próprio (~/.codex/rules/oute-guard-kill.rules), gerenciado por inteiro, copiado de forma atômica. Script que o
  # agente chama e usa pkill por dentro não passa por aqui.
  local gk="/usr/local/lib/oute/oute-guard-kill"
  jq --arg c "$gk" '.hooks.PreToolUse = ((.hooks.PreToolUse // []) | map(select(any(.hooks[]?; .command == $c) | not))
      + [{matcher: "Bash", hooks: [{type: "command", command: $c}]}])' "$cs" > "$cs.tmp" && mv "$cs.tmp" "$cs"
  mkdir -p "$HOME/.codex/rules"
  cp /usr/local/lib/oute/codex-kill.rules "$HOME/.codex/rules/oute-guard-kill.rules.tmp" \
    && mv "$HOME/.codex/rules/oute-guard-kill.rules.tmp" "$HOME/.codex/rules/oute-guard-kill.rules" \
    || log "AVISO: falha ao gravar as regras do Codex (pkill/killall)"
  # memória única = ai-memory (Bardi, 2026-09-26): auto memory nativa do Claude desligada (também via env no compose).
  # Arquivos já gravados em ~/.claude/projects/*/memory ficam onde estão (não são apagados, só deixam de ser usados).
  jq '.autoMemoryEnabled = false' "$cs" > "$cs.tmp" && mv "$cs.tmp" "$cs"

  # addons (ADR-06, #66): um link por skill do mount read-only em ~/.claude/skills e ~/.agents/skills.
  # Não sobrescreve nome existente (synced do claude.ai, .system do Codex); sem mount só avisa. Nunca aborta o boot.
  /usr/local/lib/oute/addons-link "${OUTE_ADDONS_DIR:-/opt/oute/addons}" "$HOME" \
    || log "AVISO: falha ao linkar os addons (${OUTE_ADDONS_DIR:-/opt/oute/addons})"

  # canal de aprovação (oute-propose / oute approve): instrução para os agentes, num bloco gerenciado —
  # o resto de cada arquivo (do usuário ou de outras ferramentas) não é tocado
  mkdir -p "$HOME/outbox" "$HOME/inbox" "$HOME/.pi/agent"
  local notes; for notes in "$HOME/.claude/CLAUDE.md" "$HOME/.codex/AGENTS.md" "$HOME/.pi/agent/AGENTS.md"; do
    python3 - "$notes" /usr/local/lib/oute/agent-notes.md <<'PY' || log "AVISO: falha ao atualizar $notes"
import pathlib, re, sys
path, src = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]).read_text().strip()
begin, end = "<!-- oute:managed:ops-handoff -->", "<!-- /oute:managed:ops-handoff -->"
block = f"{begin}\n{src}\n{end}\n"
text = path.read_text() if path.exists() else ""
pat = re.compile(re.escape(begin) + r".*?" + re.escape(end) + r"\n?", re.S)
new = pat.sub(lambda _: block, text) if pat.search(text) else (text.rstrip() + "\n\n" if text.strip() else "") + block
if new != text:
    path.write_text(new)
PY
  done

  # eventos operacionais (ADR-04, #124): corte do backfill = a primeira subida de uma imagem com oute-emit.
  # O que é anterior sai uma vez pelo `oute-emit backfill`; o que vem depois sai ao vivo. Gravado uma vez só.
  mkdir -p "$HOME/.oute/emit"
  [[ -s "$HOME/.oute/emit/since" ]] || date -u +%FT%TZ > "$HOME/.oute/emit/since"

  # o ai-memory deixa um .bak-<ts> a cada --apply: fica o MAIS ANTIGO (original, única cópia do que
  # havia antes de qualquer edição automática) + os 2 mais recentes (atual + anterior, #12)
  local base; for base in "$HOME/.codex/config.toml" "$HOME/.codex/hooks.json"; do
    # `|| true`: home novo (sem .bak) -> ls sai 2 e, com pipefail + set -e, derrubava o entrypoint (loop de restart, #3)
    { ls -1t "$base".bak-* 2>/dev/null || true; } | sed '1,2d;$d' | xargs -r rm -f
  done
}

# ---------------------------------------------------------------- 4. ssh
setup_ssh() {
  if [[ -f /etc/oute/authorized_keys ]]; then
    cp /etc/oute/authorized_keys "$HOME/.ssh/authorized_keys"
    chmod 700 "$HOME/.ssh"; chmod 600 "$HOME/.ssh/authorized_keys"
  else
    log "AVISO: /etc/oute/authorized_keys ausente — ssh vai recusar tudo"
  fi
  # host key persistida no volume oute-home: sobrevive a down/rebuild, known_hosts do cliente não quebra
  mkdir -p "$HOME/.oute/ssh"
  [[ -f "$HOME/.oute/ssh/ssh_host_ed25519_key" ]] || ssh-keygen -q -t ed25519 -N '' -f "$HOME/.oute/ssh/ssh_host_ed25519_key"
  sudo mkdir -p /etc/ssh/keys
  sudo cp "$HOME/.oute/ssh/ssh_host_ed25519_key" /etc/ssh/keys/ && sudo chmod 600 /etc/ssh/keys/ssh_host_ed25519_key && sudo chown root:root /etc/ssh/keys/ssh_host_ed25519_key

  # Acesso ao HOST (lab#178): usuário oute-ops (sem lxd/docker/sudo; sudo só p/ allowlist), chave própria
  # do container, aceita no host só vindo de 172.19.0.5. Pública -> lab: servers/oute-server/access/oute-ops.pub
  local key="$HOME/.ssh/oute-ops_ed25519"
  [[ -f "$key" ]] || ssh-keygen -q -t ed25519 -N '' -C "${OUTE_INSTANCE:-oute-agent}@${OUTE_HOST:-${OUTE_HOSTNAME:-oute}}" -f "$key"
  mkdir -p "$HOME/.ssh/config.d"; chmod 700 "$HOME/.ssh"
  cat > "$HOME/.ssh/config.d/oute-host.conf" <<EOF
# gerado pelo entrypoint (lab#178) — não editar
Host oute-server oute-host
  HostName ${OUTE_NET_GATEWAY:-172.19.0.1}
  HostKeyAlias oute-server
  User oute-ops
  IdentityFile $key
  IdentitiesOnly yes
  StrictHostKeyChecking accept-new
EOF
  # Include no topo: no ssh_config vale o primeiro valor encontrado -> este bloco ganha de qualquer Host antigo
  touch "$HOME/.ssh/config"
  grep -qxF 'Include ~/.ssh/config.d/*.conf' "$HOME/.ssh/config" \
    || { printf '%s\n\n' 'Include ~/.ssh/config.d/*.conf'; cat "$HOME/.ssh/config"; } > "$HOME/.ssh/config.tmp"
  [[ -f "$HOME/.ssh/config.tmp" ]] && mv "$HOME/.ssh/config.tmp" "$HOME/.ssh/config"
  chmod 600 "$HOME/.ssh/config" "$HOME/.ssh/config.d/oute-host.conf"
  log "chave do container p/ o host (oute-ops): $(cat "$key.pub")"
}

# ---------------------------------------------------------------- 5. spool do oute-emit (#166, #167)
# primeiro reconcilia a inbox (#167): decided de todo .out ainda não enviado (decisão feita com o container fora);
# com o coletor fora, vai para o spool. Depois o coletor pode subir depois do agent: tenta por ~1 min até esvaziar.
# Sem spool, sai na primeira volta. tests/oute-emit.test.sh extrai esta função (até a primeira linha "}")
flush_spool() {
  local _
  oute-emit reconcile
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
    oute-emit flush
    compgen -G "$HOME/.oute/emit/spool/*.json" >/dev/null || break
    sleep 5
  done
}

# ---------------------------------------------------------------- 5b. ~/.oute_env nos shells (#250)
# .profile (login: `oute ssh`, `oute shell`, `bash -l`) carrega o ~/.oute_env na primeira linha. .bashrc só quando o shell é
# interativo: o bash lê o .bashrc também sem ser interativo quando o stdin é um socket (o caso do shell que uma
# ferramenta abre), e a linha antiga, sem guarda e no topo, punha as credenciais no ambiente desse shell.
# A gravação troca a linha de versões anteriores (o home é volume e persiste entre containers).
# tests/entrypoint-shell-env.test.sh extrai esta função e a roda num HOME temporário.
shell_env_rc() {
  local body
  body="$(grep -vF '.oute_env' "$HOME/.profile" 2>/dev/null || true)"
  printf '%s\n%s\n' '[ -f ~/.oute_env ] && . ~/.oute_env' "$body" > "$HOME/.profile"
  body="$(grep -vF '.oute_env' "$HOME/.bashrc" 2>/dev/null || true)"
  printf '%s\n%s\n' 'case $- in *i*) [ -f ~/.oute_env ] && . ~/.oute_env ;; esac' "$body" > "$HOME/.bashrc"
  return 0
}

# ---------------------------------------------------------------- 5c. shims na frente do PATH (#931)
# O ~/.profile do Ubuntu carrega o ~/.bashrc e DEPOIS põe ~/.local/bin na frente: no shell de login (`oute ssh`,
# `bash -l`) o claude/codex do home vinha antes do shim, sem worktree por sessão nem marca. A linha do agent-wrap vai no
# fim dos dois arquivos (uma vez em cada; o home é volume e persiste entre containers).
# tests/entrypoint-agent-wrap.test.sh extrai esta função e a roda num HOME temporário.
agent_wrap_rc() {
  local wrap="${OUTE_AGENT_WRAP:-/usr/local/lib/oute/agent-wrap.sh}" f
  for f in "$HOME/.bashrc" "$HOME/.profile"; do
    grep -qF "$wrap" "$f" 2>/dev/null || printf '\n%s\n' "[ -f $wrap ] && . $wrap" >> "$f"
  done
  return 0
}

# ---------------------------------------------------------------- run
case "$MODE" in
  serve)
    setup_integrations
    setup_agents
    setup_ssh
    # env pros logins ssh
    # declare -px cita os valores (espaços, vírgulas, '=' não quebram o source)
    declare -px | grep -E '^declare -x (GH_|OUTE_|AI_MEMORY|GOOGLE_APP|AWS_|RCLONE_CONFIG_|OTEL_|CLAUDE_CODE_|SONAR_)' \
      > "$HOME/.oute_env"
    shell_env_rc
    # claude/codex no checkout principal de um repo -> sessão numa worktree própria (oute-task): shims na frente do PATH
    agent_wrap_rc

    # oute-emit (#166, #167): reconcilia a inbox e reenvia o spool em segundo plano (a subida não espera)
    flush_spool </dev/null >/dev/null 2>&1 &

    # agentes no home (#195): claude/codex, conferidos por sha256 (#199), para se atualizarem sozinhos (a subida não espera)
    mkdir -p "$HOME/.oute"
    oute-agents-install </dev/null >"$HOME/.oute/agents-install.log" 2>&1 &

    # plugin herdr oute.rodada (#722, protótipo): estado da rodada, cota e custo no sidebar. `plugin link` registra com
    # ou sem servidor no ar e é idempotente; falha não impede a subida
    log "ligando plugin herdr oute.rodada"
    herdr plugin link /usr/local/lib/oute/herdr-plugins/oute.rodada </dev/null >/dev/null 2>&1 \
      || log "AVISO: herdr plugin link oute.rodada falhou"

    log "iniciando herdr server"
    # sem SHELL o herdr abre o pane em /bin/sh (dash, sem readline: seta para cima vira ^[[A) (#428)
    export SHELL=/bin/bash
    herdr server start >/dev/null 2>&1 || herdr server >/dev/null 2>&1 &
    # watch das rodadas abertas (#821, L3): o reinício do container os derrubou; religa um por rodada, também na triagem (#974),
    # e fecha a rodada esquecida (#975); o `oute update` mostra o swarm-religar.log
    if oute-swarm religar </dev/null >"$HOME/.oute/swarm-religar.log" 2>&1; then
      # uma linha por watch religado (ou pulado, com watch vivo): vai ao log do container (#821, achado 7)
      sed 's/^/[oute] religar: /' "$HOME/.oute/swarm-religar.log" >&2
    else
      log "AVISO: oute-swarm religar falhou"
    fi
    log "iniciando sshd :2222"
    exec sudo /usr/sbin/sshd -D -e
    ;;
  shell) exec bash -l ;;
  *)     exec "$@" ;;
esac
