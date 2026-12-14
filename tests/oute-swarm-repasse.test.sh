#!/usr/bin/env bash
# Testes do oute-swarm, tema: repasse da sessão ao dispatcher (#952). O Bardi escreveu no pane de uma sessão o que era para
# o dispatcher; `oute-swarm repassa` grava `repasse <sessão>: <texto>` no log da rodada (OUTE_SWARM_ROUND da sessão), e o
# watch entrega `[repasse]` ao dispatcher uma vez. Bash puro, sem herdr, gh nem rede (dublês e apoio em tests/lib/swarm.sh).
# Uso: tests/oute-swarm-repasse.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/swarm.sh"
. "$ROOT/tests/lib/swarm-otlp.sh"
guarda_start "$TMP/guarda"
trap 'guarda_stop; rcv_stop; rm -rf "${TMP:?}"' EXIT

# rep <pasta> <OUTE_SWARM_ROUND> <args…>: roda o repassa como a sessão, na pasta dada; $OUT, $ERR e $RC
rep() {
  local dir="$1"
  local r="$2"
  shift 2
  OUT="$(cd "$dir" && env -u OUTE_SWARM_ID PATH="$BIN:$PATH" HOME="$H" FAKE="$FAKE" OUTE_LIB="$ROOT/docker" ${r:+OUTE_SWARM_ROUND=$r} \
         "$SWARM" repassa "$@" 2>"$FAKE/err")"; RC=$?; ERR="$(cat "$FAKE/err")"
  return 0
}

# 1. a sessão 7-foo (worktree repo-7-foo) repassa: linha no log com o nome da sessão
CASE=repassa; round "$CASE"
git -C "$REPO" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
git -C "$REPO" worktree add -q -b feat/7-foo "$TMP/$CASE/repo-7-foo"
rep "$TMP/$CASE/repo-7-foo" swarm-test "pode seguir com o merge do #12"
check "952 repassa: código 0 e confirmação"                bash -c '[ "$1" -eq 0 ] && grep -qF "repassado ao dispatcher da rodada swarm-test" <<<"$2"' _ "$RC" "$OUT"
check "952 repassa: linha com a sessão no log"             grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z repasse 7-foo: pode seguir com o merge do #12$' "$STATE/log"
rep "$TMP/$CASE/repo-7-foo" swarm-test "$(printf 'um\ndois')"
check "952 repassa: uma linha só"                          grep -qE ' repasse 7-foo: um dois$' "$STATE/log"
t0="$(wc -l < "$STATE/log")"
rep "$TMP/$CASE/repo-7-foo" swarm-test ""
check "952 repassa vazio: erro, nada gravado"              bash -c '[ "$1" -eq 1 ] && [ "$(wc -l < "$2")" -eq "$3" ]' _ "$RC" "$STATE/log" "$t0"
rep "$TMP/$CASE/repo-7-foo" "" "x"
check "952 repassa sem rodada: erro, nada gravado"         bash -c '[ "$1" -eq 1 ] && grep -qF "sem rodada" <<<"$2" && [ "$(wc -l < "$3")" -eq "$4" ]' _ "$RC" "$ERR" "$STATE/log" "$t0"
rep "$TMP/$CASE/repo-7-foo" swarm-outra "x"
check "952 repassa com rodada que não existe: erro"        [ "$RC" -eq 1 ]

# 2. watch: o repasse que chega depois da primeira passada sai uma vez como [repasse], na fila do dispatcher (não só no log)
CASE=watch; dround "$CASE"
cat > "$FAKE/on-sleep-1" <<'SH'
echo "2026-01-01T00:00:04Z repasse 7-foo: 2" >> "$STATE/log"
SH
wd
check "952 watch: código 0"                                [ "$RC" -eq 0 ]
check "952 watch: [repasse] uma vez, com a sessão e o texto" bash -c '[ "$(grep -c "\[repasse\] 7-foo: 2 (o Bardi escreveu no pane da sessão)" <<<"$1")" -eq 1 ]' _ "$OUT"
check "952 watch: o repasse chega ao dispatcher"           grep -qF '[repasse] 7-foo: 2' "$FAKE/typed.log"

check_end
