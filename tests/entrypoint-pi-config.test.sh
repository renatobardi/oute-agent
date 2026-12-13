#!/usr/bin/env bash
# Configuração do Pi (#919): a pi_config do docker/entrypoint.sh (extraída por sed) num HOME temporário. Confere o provider
# `oute` do ~/.pi/agent/models.json (URL do llm-proxy-pi, API OpenAI-compatível, chave fictícia, modelos de
# OUTE_PI_MODELS), o padrão do settings.json, que o resto dos dois arquivos fica (edição estrutural, jq) e que sem as
# variáveis nada é tocado. Sem Docker, sem rede.
# Uso: tests/entrypoint-pi-config.test.sh   (sai != 0 se algo falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
command -v jq >/dev/null || die "precisa de jq"

eval "$(sed -n '/^pi_config() {/,/^}/p' "$ROOT/docker/entrypoint.sh")"
log() { printf '%s\n' "$*" >> "$TMP/log"; return 0; }
URL="$(printf '%s://%s:%s/api/v1' http llm-proxy-pi 8440)"

# ---------------------------------------------------------------- sem variáveis: nada muda
H="$TMP/vazio"; mkdir -p "$H"
HOME="$H" OUTE_PI_LLM_URL="" OUTE_PI_MODELS="" pi_config
check "sem OUTE_PI_MODELS: ~/.pi não é criado"       [ ! -e "$H/.pi" ]
check "sem OUTE_PI_MODELS: avisa no log"             grep -qF 'pi: sem OUTE_PI_LLM_URL ou OUTE_PI_MODELS' "$TMP/log"

# ---------------------------------------------------------------- home antigo (provider do jev-router) com o resto preservado
H="$TMP/antigo"; mkdir -p "$H/.pi/agent"
jq -n '{providers: {oute: {baseUrl: "velho", apiKey: "$OUTE_ROUTER_KEY", models: [{id: "jev-router"}]},
        ollama: {baseUrl: "local", models: [{id: "q"}]}}}' > "$H/.pi/agent/models.json"
jq -n '{defaultProvider: "oute", defaultModel: "jev-router", theme: "dark"}' > "$H/.pi/agent/settings.json"
HOME="$H" OUTE_PI_LLM_URL="$URL" OUTE_PI_MODELS="anthropic/modelo-a, openai/modelo-b,," pi_config
M="$H/.pi/agent/models.json"; S="$H/.pi/agent/settings.json"
check "provider oute: URL do llm-proxy-pi"           jqe --arg u "$URL" '.providers.oute.baseUrl == $u' "$M"
check "provider oute: API OpenAI-compatível"         jqe '.providers.oute.api == "openai-completions"' "$M"
check "provider oute: chave fictícia, sem a antiga"  jqe '.providers.oute.apiKey == "sem-chave-no-agent"' "$M"
check "provider oute: os modelos, sem espaço e vazio" jqe '[.providers.oute.models[].id] == ["anthropic/modelo-a", "openai/modelo-b"]' "$M"
check "outro provider do usuário fica"              jqe '.providers.ollama.baseUrl == "local"' "$M"
check "padrão: provider oute e o primeiro modelo"    jqe '.defaultProvider == "oute" and .defaultModel == "anthropic/modelo-a"' "$S"
check "o resto do settings.json fica"                jqe '.theme == "dark"' "$S"

# ---------------------------------------------------------------- home novo e segunda subida
H="$TMP/novo"; mkdir -p "$H"
HOME="$H" OUTE_PI_LLM_URL="$URL" OUTE_PI_MODELS="x/um" pi_config
HOME="$H" OUTE_PI_LLM_URL="$URL" OUTE_PI_MODELS="x/um" pi_config
check "home novo: arquivos criados"                  bash -c '[ -s "$1/.pi/agent/models.json" ] && [ -s "$1/.pi/agent/settings.json" ]' _ "$H"
check "segunda subida: um modelo só"                 jqe '.providers.oute.models | length == 1' "$H/.pi/agent/models.json"

check_end
