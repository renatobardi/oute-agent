#!/usr/bin/env bash
# Configuração do Pi (#919): a pi_config do docker/entrypoint.sh (extraída por sed) num HOME temporário. Confere o provider
# `openrouter` embutido do ~/.pi/agent/models.json só com a URL do llm-proxy-pi e a chave fictícia (o catálogo do Pi dá
# contexto e o resto), o provider `oute` antigo removido, o padrão e o `enabledModels` do settings.json (de OUTE_PI_MODELS),
# que o resto dos dois arquivos fica (edição estrutural, jq) e que sem as variáveis nada é tocado. Sem Docker, sem rede.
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

# ---------------------------------------------------------------- home da 0.8.16 (provider oute) com o resto preservado
H="$TMP/antigo"; mkdir -p "$H/.pi/agent"
jq -n --arg u "$URL" '{providers: {oute: {baseUrl: $u, api: "openai-completions", apiKey: "sem-chave-no-agent", models: [{id: "x/velho"}]},
        openrouter: {headers: {"X-Title": "meu"}}, ollama: {baseUrl: "local", models: [{id: "q"}]}}}' > "$H/.pi/agent/models.json"
jq -n '{defaultProvider: "oute", defaultModel: "x/velho", theme: "dark"}' > "$H/.pi/agent/settings.json"
HOME="$H" OUTE_PI_LLM_URL="$URL" OUTE_PI_MODELS="nvidia/modelo-a:free, z-ai/modelo-b,," pi_config
M="$H/.pi/agent/models.json"; S="$H/.pi/agent/settings.json"
check "openrouter: URL do llm-proxy-pi"              jqe --arg u "$URL" '.providers.openrouter.baseUrl == $u' "$M"
check "openrouter: chave fictícia"                   jqe '.providers.openrouter.apiKey == "sem-chave-no-agent"' "$M"
check "openrouter: sem lista de modelos (vale o catálogo do Pi)" jqe '.providers.openrouter | has("models") | not' "$M"
check "openrouter: o que o usuário pôs fica"         jqe '.providers.openrouter.headers["X-Title"] == "meu"' "$M"
check "provider oute da 0.8.16 sai"                  jqe '.providers | has("oute") | not' "$M"
check "outro provider do usuário fica"              jqe '.providers.ollama.baseUrl == "local"' "$M"
check "padrão: openrouter e o primeiro modelo"       jqe '.defaultProvider == "openrouter" and .defaultModel == "nvidia/modelo-a:free"' "$S"
check "enabledModels: a lista, sem espaço e vazio"   jqe '.enabledModels == ["nvidia/modelo-a:free", "z-ai/modelo-b"]' "$S"
check "o resto do settings.json fica"                jqe '.theme == "dark"' "$S"

# ---------------------------------------------------------------- home novo e segunda subida
H="$TMP/novo"; mkdir -p "$H"
HOME="$H" OUTE_PI_LLM_URL="$URL" OUTE_PI_MODELS="x/um" pi_config
HOME="$H" OUTE_PI_LLM_URL="$URL" OUTE_PI_MODELS="x/um" pi_config
check "home novo: arquivos criados"                  bash -c '[ -s "$1/.pi/agent/models.json" ] && [ -s "$1/.pi/agent/settings.json" ]' _ "$H"
check "segunda subida: igual à primeira"             jqe --arg u "$URL" '.providers == {openrouter: {baseUrl: $u, apiKey: "sem-chave-no-agent"}}' "$H/.pi/agent/models.json"
check "segunda subida: enabledModels com um só"      jqe '.enabledModels == ["x/um"]' "$H/.pi/agent/settings.json"

check_end
