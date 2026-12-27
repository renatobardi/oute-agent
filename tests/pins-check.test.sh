#!/usr/bin/env bash
# Testes do scripts/pins-check (#923). Bash puro, sem rede: repo falso (Dockerfile, compose, requirements.in) e
# respostas de npm, PyPI e GitHub em arquivos (file://). Confere a saída e o código: 0, 1 (atrasado), 2 (sem fonte).
# Uso: tests/pins-check.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
command -v jq >/dev/null || die "precisa de jq"

# ---------------------------------------------------------------- fixture
repo() {
  local r="$TMP/repo"
  mkdir -p "$r/docker/agent-studio"
  printf '%s\n' 'FROM ubuntu:24.04' 'ARG NODE_MAJOR=22' 'ARG BW_CLI_VERSION=2026.11.2' \
    'ARG CLAUDE_CODE_VERSION=2.1.332' 'ARG CODEX_VERSION=0.177.4' 'ARG PI_VERSION=1.10.0' 'ARG HERDR_VERSION=0.9.5' \
    'ARG RCLONE_VERSION=1.76.1' 'ARG GH_VERSION=2.107.0' 'ARG UV_VERSION=0.13.15' 'ARG AWS_CLI_VERSION=2.43.7' \
    'ARG GCLOUD_VERSION=594.0.1' 'ARG OCI_CLI_VERSION=3.98.0' 'ARG FIREFOX_VERSION=140.17.0esr' \
    'ARG AI_MEMORY_VERSION=2.5.2' > "$r/docker/Dockerfile"
  printf '%s\n' '    image: akitaonrails/ai-memory:${OUTE_AI_MEMORY_VERSION:-2.5.2}' \
    '    image: ${OUTE_SURREALDB_IMAGE:-surrealdb/surrealdb:v3.3.0@sha256:abc}' \
    '    image: otel/opentelemetry-collector-contrib:${OUTE_OTELCOL_VERSION:-0.167.0}' > "$r/docker/compose.yaml"
  printf '%s\n' 'duckdb==1.5.6' 'fastapi==0.168.0' 'uvicorn==0.56.0' 'opentelemetry-sdk==1.46.1' 'jinja2==3.1.6' \
    > "$r/docker/agent-studio/requirements.in"
  return 0
}
npm() { # pacote, stable, latest
  local pkg="$1" st="$2" la="$3"
  mkdir -p "$(dirname "$TMP/npm/$pkg")"
  if [[ -n "$st" ]]; then
    jq -n --arg s "$st" --arg l "$la" '{"dist-tags": {stable: $s, latest: $l}}' > "$TMP/npm/$pkg"
  else
    jq -n --arg l "$la" '{"dist-tags": {latest: $l}}' > "$TMP/npm/$pkg"
  fi
  return 0
}
pypi() {
  local pkg="$1" v="$2"
  mkdir -p "$TMP/pypi/$pkg"
  jq -n --arg v "$v" '{info: {version: $v}}' > "$TMP/pypi/$pkg/json"
  return 0
}
gh_rel() {
  local repo="$1" tag="$2"
  mkdir -p "$TMP/gh/$repo/releases"
  jq -n --arg t "$tag" '{tag_name: $t}' > "$TMP/gh/$repo/releases/latest"
  return 0
}
fontes() { # tudo igual ao repo falso
  npm @anthropic-ai/claude-code 2.1.332 2.1.346
  npm @openai/codex "" 0.177.4
  npm @bitwarden/cli "" 2026.11.2
  npm @earendil-works/pi-coding-agent "" 1.10.0
  gh_rel herdrdev/herdr v0.9.5; gh_rel rclone/rclone v1.76.1; gh_rel cli/cli v2.107.0; gh_rel astral-sh/uv 0.13.15
  gh_rel akitaonrails/ai-memory v2.5.2; gh_rel surrealdb/surrealdb v3.3.0
  gh_rel open-telemetry/opentelemetry-collector-releases v0.167.0
  mkdir -p "$TMP/gh/aws/aws-cli"; echo '[{"name":"2.43.7"},{"name":"2.43.6"}]' > "$TMP/gh/aws/aws-cli/tags"
  pypi oci-cli 3.98.0; pypi duckdb 1.5.6; pypi fastapi 0.168.0; pypi uvicorn 0.56.0
  pypi opentelemetry-sdk 1.46.1; pypi jinja2 3.1.6
  return 0
}
run() {
  OUT="$(PINS_ROOT="$TMP/repo" PINS_NPM="file://$TMP/npm" PINS_PYPI="file://$TMP/pypi" PINS_GH="file://$TMP/gh" \
    "$ROOT/scripts/pins-check" 2>&1)"; RC=$?
  return 0
}
linha() { # produto, estado
  local prod="$1" est="$2"
  grep -qE "^${est} +${prod} " <<<"$OUT"
  return $?
}

# ---------------------------------------------------------------- casos
repo; fontes; run
check "tudo na estável: saída 0" [ "$RC" -eq 0 ]
check "claude-code usa a dist-tag stable, não a latest" linha claude-code ok
check "codex sem stable cai na latest" linha codex ok
check "aws-cli pela tag mais nova" linha aws-cli ok
check "surrealdb lido da imagem com digest no compose" linha surrealdb ok
check "ai-memory servidor lido do compose" linha 'ai-memory \(servidor\)' ok
check "sem fonte automática listados" has 'sem fonte automática: gcloud (594.0.1), Firefox ESR (140.17.0esr), Node (22.x), base ubuntu:24.04'

gh_rel surrealdb/surrealdb v4.0.2; pypi duckdb 2.0.1; run
check "pin atrasado: saída 1" [ "$RC" -eq 1 ]
check "surrealdb ATRASADO com a estável" has_line "$(printf '%-10s %-28s %-14s %s' ATRASADO surrealdb 3.3.0 4.0.2)"
check "duckdb ATRASADO" linha duckdb ATRASADO
check "os outros seguem ok" linha herdr ok

# adiados (config/pins-adiados): atrasado de propósito não muda o código de saída
mkdir -p "$TMP/repo/config"
printf '%s\n' '# duckdb comentário não adia' 'duckdb #920 adiado' 'surrealdb' > "$TMP/repo/config/pins-adiados"; run
check "adiados: saída 0" [ "$RC" -eq 0 ]
check "duckdb ADIADO com o motivo" has_line "$(printf '%-10s %-28s %-14s %s' ADIADO duckdb 1.5.6 '2.0.1 (#920 adiado)')"
check "adiado sem motivo diz adiado" has_line "$(printf '%-10s %-28s %-14s %s' ADIADO surrealdb 3.3.0 '4.0.2 (adiado)')"
pypi fastapi 0.169.0; run
check "adiado não esconde outro atrasado: saída 1" [ "$RC" -eq 1 ]
check "fastapi segue ATRASADO" linha fastapi ATRASADO
pypi fastapi 0.168.0; pypi duckdb 1.5.6; gh_rel surrealdb/surrealdb v3.3.0; run
check "adiado já na estável sai ok" linha duckdb ok
# produto com espaços na linha (ai-memory (servidor)): adia só ele, não o ai-memory (imagem)
printf '%s\n' 'ai-memory (servidor) #1009 decisão do Bardi' > "$TMP/repo/config/pins-adiados"
gh_rel akitaonrails/ai-memory v2.6.0; run
check "produto com espaços: servidor ADIADO com o motivo" has_line "$(printf '%-10s %-28s %-14s %s' ADIADO 'ai-memory (servidor)' 2.5.2 '2.6.0 (#1009 decisão do Bardi)')"
check "produto com espaços: imagem segue ATRASADO" linha 'ai-memory \(imagem\)' ATRASADO
gh_rel akitaonrails/ai-memory v2.5.2
OUT="$(PINS_ROOT="$TMP/repo" PINS_ADIADOS="$TMP/nao-existe" PINS_NPM="file://$TMP/npm" PINS_PYPI="file://$TMP/pypi" \
  PINS_GH="file://$TMP/gh" "$ROOT/scripts/pins-check" 2>&1)"; RC=$?
check "PINS_ADIADOS sem arquivo: nada adiado, saída 0" [ "$RC" -eq 0 ]
rm -rf "${TMP:?}/repo/config"

# PINS_GH_TOKEN: só nas consultas ao GitHub, pela entrada padrão do curl, nunca nos argumentos nem na saída
FB="$TMP/fakebin"; mkdir -p "$FB"
cat > "$FB/curl" <<'SH'
#!/usr/bin/env bash
in=""; [[ " $* " == *" -H @- "* ]] && in="$(cat)"
printf '%s\n' "$*" >> "$F_CURL_ARGS"
[[ -z "$in" ]] || printf '%s\n' "$in" >> "$F_CURL_HDR"
if [[ -n "$in" ]]; then printf '%s\n' "$in" | "$F_CURL_REAL" "$@"; else exec "$F_CURL_REAL" "$@"; fi
SH
chmod +x "$FB/curl"
TOKEN="tk-$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
OUT="$(F_CURL_REAL="$(command -v curl)" F_CURL_ARGS="$TMP/curl.args" F_CURL_HDR="$TMP/curl.hdr" PATH="$FB:$PATH" \
  PINS_GH_TOKEN="$TOKEN" PINS_ROOT="$TMP/repo" PINS_NPM="file://$TMP/npm" PINS_PYPI="file://$TMP/pypi" \
  PINS_GH="file://$TMP/gh" "$ROOT/scripts/pins-check" 2>&1)"; RC=$?
check "com token: saída 0" [ "$RC" -eq 0 ]
check "token nunca nos argumentos do curl" bash -c '! grep -qF "$1" "$2"' _ "$TOKEN" "$TMP/curl.args"
check "token nunca na saída" hasnt_str "$TOKEN"
check "cabeçalho com o token nas 9 consultas ao GitHub" bash -c '[ "$(grep -cxF "Authorization: Bearer $1" "$2")" -eq 9 ]' _ "$TOKEN" "$TMP/curl.hdr"
check "npm e PyPI sem cabeçalho" bash -c '! grep -E "/(npm|pypi)/" "$1" | grep -q -- "-H @-"' _ "$TMP/curl.args"

rm -f "${TMP:?}/gh/cli/cli/releases/latest"; run
check "fonte que falha: saída 2" [ "$RC" -eq 2 ]
check "fonte que falha vira SEM-FONTE" linha gh SEM-FONTE
check "SEM-FONTE não derruba as outras" linha rclone ok

fontes; sed -i.bak '/^ARG UV_VERSION=/d' "$TMP/repo/docker/Dockerfile"; run
check "pin ausente no repo: saída 2" [ "$RC" -eq 2 ]
check "pin ausente avisa" has 'pin de uv não encontrado'

check_end
