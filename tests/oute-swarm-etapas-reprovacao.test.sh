#!/usr/bin/env bash
# Testes do oute-swarm, tema: publicar depois de 2 reprovações (#993). O `step review` recusa a 3ª revisão; o `step publish`
# publica a revisão mais recente como `reprovado`, sem veredito novo. Bash puro, dublês em tests/lib/swarm.sh.
# Uso: tests/oute-swarm-etapas-reprovacao.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/swarm.sh"
. "$ROOT/tests/lib/swarm-otlp.sh"
guarda_start "$TMP/guarda"
trap 'guarda_stop; rcv_stop; rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/swarm-reviewer.sh"

swr() {
  OUT="$(env PATH="$RBIN:$BIN:$PATH" HOME="$H" FAKE="$FAKE" OUTE_LIB="$ROOT/docker" HERDR_ENV=1 HERDR_WORKSPACE_ID=w1 \
         OUTE_SWARM_ID=swarm-test OUTE_SWARM_REPO="$REPO" OUTE_SWARM_MAX=3 "$SWARM" "$@" 2>"$FAKE/err")"; RC=$?; ERR="$(cat "$FAKE/err")"
  return 0
}
bad_json() { printf '{"veredito":"reprovado","achados":[{"trecho":"o PR passou","regra":2,"motivo":"falta a decisão na primeira linha"}]}' > "$FAKE/rev/answer"; return 0; }
etapa() { local f="$1" text="$2"; mkdir -p "$STATE/etapas"; printf '%s' "$text" > "$STATE/etapas/$f.md"; return $?; }
nlog() { cat "$STATE/log" 2>/dev/null | grep -c ' etapa ' || true; return 0; }
TXT=$'## Decisão\n1. aprovar o fechamento da rodada\n\n## Ações\n- nenhuma\n\n## Detalhe\nA #507 abriu o PR #600.\n'
WR=claude-sonnet-5-5

# 1. duas reprovações, r3 sem veredito: o publish sai reprovado
CASE=reprova; round "$CASE"; rcv_start "$TMP/$CASE/rcv"; mkdir -p "$FAKE/rev"; bad_json
etapa fechamento.r1 "$TXT"; swr step review fechamento --writer $WR
etapa fechamento.r2 "${TXT}Corrigido.
"; swr step review fechamento --writer $WR
etapa fechamento.r3 "${TXT}Corrigido de novo.
"
swr step review fechamento --writer $WR
check "3ª revisão: o review recusa e manda publicar a mais recente" bash -c '[ "$1" -eq 1 ] && grep -qF "já teve 2 reprovações" <<<"$2" && grep -qF "publique a revisão mais recente com step publish" <<<"$2"' _ "$RC" "$ERR"
swr step publish fechamento
check "r3 sem veredito: o publish sai reprovado (sem exigir veredito novo)" bash -c '[ "$1" -eq 0 ] && grep -qxF "etapa fechamento r3 publicada (reprovado)" <<<"$2" && [ "$3" -eq 1 ]' _ "$RC" "$OUT" "$(nlog)"
check "linha do log: r3, reprovado, sha256 do texto da r3" bash -c 'grep -q " etapa fechamento - 3 reprovado $2 " "$1"' _ "$STATE/log" "$(sha256sum "$STATE/etapas/fechamento.r3.md" | cut -d' ' -f1)"
swr step publish fechamento
check "publicar a mesma r3 de novo: recusa" bash -c '[ "$1" -eq 1 ] && grep -qF "já foi publicada (última: r3)" <<<"$2"' _ "$RC" "$ERR"

rcv_stop
# 2. uma só reprovação: r2 sem veredito continua recusada
CASE=uma; round "$CASE"; rcv_start "$TMP/$CASE/rcv"; mkdir -p "$FAKE/rev"; bad_json
etapa fechamento.r1 "$TXT"; swr step review fechamento --writer $WR
etapa fechamento.r2 "${TXT}Corrigido.
"
swr step publish fechamento
check "1 reprovação e r2 sem veredito: recusa, nada publicado" bash -c '[ "$1" -eq 1 ] && grep -qF "sem veredito do revisor para o sha256 deste texto" <<<"$2" && [ "$3" -eq 0 ]' _ "$RC" "$ERR" "$(nlog)"

rcv_stop
# 3. 2 reprovações e texto da r3 mudado depois: ainda publica o texto atual como reprovado
CASE=muda; round "$CASE"; rcv_start "$TMP/$CASE/rcv"; mkdir -p "$FAKE/rev"; bad_json
etapa fechamento.r1 "$TXT"; swr step review fechamento --writer $WR
etapa fechamento.r2 "${TXT}Corrigido.
"; swr step review fechamento --writer $WR
etapa fechamento.r3 "${TXT}A.
"; etapa fechamento.r3 "${TXT}B.
"
swr step publish fechamento
check "texto da r3 reescrito: publica o texto atual como reprovado" bash -c '[ "$1" -eq 0 ] && grep -qF "r3 publicada (reprovado)" <<<"$2" && grep -q " reprovado $3 " "$4"' _ "$RC" "$OUT" "$(sha256sum "$STATE/etapas/fechamento.r3.md" | cut -d' ' -f1)" "$STATE/log"

rcv_stop
# 4. texto com segredo continua recusado
CASE=segredo; round "$CASE"; rcv_start "$TMP/$CASE/rcv"; mkdir -p "$FAKE/rev"; bad_json
etapa fechamento.r1 "$TXT"; swr step review fechamento --writer $WR
etapa fechamento.r2 "${TXT}Corrigido.
"; swr step review fechamento --writer $WR
etapa fechamento.r3 "${TXT}ghp_$(printf 'a%.0s' $(seq 1 36))
"
swr step publish fechamento
check "2 reprovações e r3 com segredo: o publish recusa" bash -c '[ "$1" -eq 1 ] && [ "$2" -eq 0 ]' _ "$RC" "$(nlog)"
rcv_stop
guarda_check
guarda_stop
check_end
