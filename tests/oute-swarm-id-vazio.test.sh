#!/usr/bin/env bash
# Testes do oute-swarm, tema: OUTE_SWARM_ID vazio (#897). Sem a variável e fora da worktree de um dispatcher, todo subcomando que
# grava na rodada descobre a rodada pela sessão (OUTE_SWARM_ROUND) ou recusa com o código 10, sem gravar em outra rodada (antes
# caía na "rodada mais recente": swarm-1213-1652 gravou na swarm-1012-2122). Dentro da worktree do dispatcher, a rodada dela.
# Bash puro, sem herdr nem rede (dublês e apoio em tests/lib/swarm.sh). Uso: tests/oute-swarm-id-vazio.test.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/swarm.sh"

# duas rodadas: swarm-test (a do caso) e swarm-outra, a mais recente, que o código antigo escolhia
CASE=vazio; round "$CASE"
OTHER="$H/.oute/swarm/swarm-outra"; mkdir -p "$OTHER"
cp "$STATE/meta" "$OTHER/meta"; cp "$STATE/spawned" "$OTHER/spawned"; touch "$STATE/log" "$OTHER/log"
NEUTRO="$TMP/$CASE/neutro"; mkdir -p "$NEUTRO"   # fora de qualquer repo

# nid <dir> <args…>: roda no <dir> com OUTE_SWARM_ID vazio (definida, mas ""); OUTE_SWARM_ROUND vem de $ROUND, se houver
nid() {
  local d="$1"; shift
  OUT="$(cd "$d" && env PATH="$BIN:$PATH" HOME="$H" FAKE="$FAKE" OUTE_LIB="$ROOT/docker" HERDR_ENV=1 HERDR_WORKSPACE_ID=w1 \
         OUTE_SWARM_ID= ${ROUND:+OUTE_SWARM_ROUND="$ROUND"} OUTE_SWARM_REPO="$REPO" OUTE_SWARM_MAX=3 \
         "$SWARM" "$@" 2>"$FAKE/err")"; RC=$?; ERR="$(cat "$FAKE/err")"
  return 0
}
snap() { cat "$STATE/log" "$OTHER/log" "$STATE/spawned" "$OTHER/spawned" "$STATE/closed" "$OTHER/closed" "$STATE/autorizacao" 2>/dev/null | md5sum; ls "$STATE" "$OTHER" | md5sum; return 0; }

# 1. cada subcomando que grava na rodada: recusa com 10, mensagem nomeando a variável, nada gravado em nenhuma rodada
ROUND=""
for c in 'ask pergunta' 'answered' 'subagente motivo' 'estado' 'tell 7-foo oi' 'close 7-foo --yes' 'close --all --yes' 'step publish triagem' 'watch'; do
  before="$(snap)"
  # shellcheck disable=SC2086
  nid "$NEUTRO" $c
  check "sem id e fora do dispatcher: '$c' recusa com 10"  [ "$RC" -eq 10 ]
  check "'$c': mensagem cita OUTE_SWARM_ID"                grep -qF 'OUTE_SWARM_ID vazio' <<<"$ERR"
  check "'$c': nada gravado em nenhuma rodada"             [ "$(snap)" = "$before" ]
done
nid "$NEUTRO" spawn 9-novo "faz"
check "spawn sem id e fora do dispatcher: segue em avulso, nunca em rodada existente" bash -c '[ ! -s "$1" ] && [ ! -s "$2" ] && [ ! -e "$3/9-novo" ]' _ "$STATE/log" "$OTHER/log" "$STATE"

# 2. OUTE_SWARM_ROUND (a sessão aberta pelo spawn): descobre a rodada certa, mesmo com outra mais recente
ROUND=swarm-test
nid "$NEUTRO" subagente "da sessão"
check "com OUTE_SWARM_ROUND: grava na rodada dela"       bash -c '[ "$1" -eq 0 ] && grep -qE " subagente da sessão\$" "$2" && [ ! -s "$3" ]' _ "$RC" "$STATE/log" "$OTHER/log"
ROUND=swarm-inexistente
nid "$NEUTRO" subagente "x"
check "OUTE_SWARM_ROUND sem rodada: recusa com 10"       [ "$RC" -eq 10 ]

# 3. worktree do dispatcher (branch sessao/swarm-test): a rodada dela, com o aviso, não a mais recente
ROUND=""; coord "$TMP/$CASE/disp" sessao/swarm-test
nid "$TMP/$CASE/disp" subagente "do dispatcher"
check "worktree do dispatcher: grava na rodada dela"     bash -c '[ "$1" -eq 0 ] && grep -qE " subagente do dispatcher\$" "$2" && [ ! -s "$3" ]' _ "$RC" "$STATE/log" "$OTHER/log"
check "worktree do dispatcher: avisa que assumiu"        grep -qF 'assumindo a rodada swarm-test' <<<"$ERR"

# 4. com OUTE_SWARM_ID definida, nada muda
sw subagente "com id"
check "com OUTE_SWARM_ID: grava na rodada dela"          bash -c '[ "$1" -eq 0 ] && grep -qE " subagente com id\$" "$2"' _ "$RC" "$STATE/log"
check_end
