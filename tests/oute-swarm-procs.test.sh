#!/usr/bin/env bash
# Testes do oute-swarm, tema: processos órfãos da worktree da aba fechada (#1005). `close` encerra os processos do próprio
# usuário cujo comando aponta para a worktree da aba, e só eles; diz numa linha quantos e quais pids.
# Bash puro, sem herdr, gh nem rede de verdade (dublês e apoio em tests/lib/swarm.sh e tests/lib/swarm-procs.sh).
# Uso: tests/oute-swarm-procs.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/otlp.sh"
guarda_start "$TMP/guarda"
rcv_stop   # sem receptor neste arquivo (#815)
. "$ROOT/tests/lib/swarm.sh"
. "$ROOT/tests/lib/swarm-procs.sh"
trap 'proc_cleanup; rm -rf "${TMP:?}"' EXIT
export OUTE_SWARM_TMP="$TMP/nao-existe"

# cenário: worktree da sessão 7-foo, a de 8-bar, uma pasta irmã de nome parecido (7-foobar) e processos em cada uma
cenario() {
  local rodada="$1"
  round "$rodada"; wt_add 7-foo; W7="$WT"; wt_add 8-bar; W8="$WT"
  W7B="$(dirname "$REPO")/$(basename "$REPO")-7-foobar"; mkdir -p "$W7B"
  proc_start "$W7/src/run.py"; P7A="$PROC"
  proc_start "--dir=$W7" ignora-term; P7B="$PROC"
  proc_start "$W8/src/run.py"; P8="$PROC"
  proc_start "$W7B/run.py"; P7B2="$PROC"
  proc_start "outro-comando-sem-caminho"; PSEM="$PROC"
  sleep 0.3 2>/dev/null || true
  return 0
}

CASE=fecha; cenario "$CASE"
sw close 7-foo --yes
check "close: código 0"                                    [ "$RC" -eq 0 ]
check "close: processo com a worktree no comando morre"    bash -c '! kill -0 "$1" 2>/dev/null' _ "$P7A"
check "close: processo que ignora SIGTERM morre (SIGKILL)" bash -c '! kill -0 "$1" 2>/dev/null' _ "$P7B"
check "close: processo de outra worktree segue vivo"       proc_alive "$P8"
check "close: pasta de nome parecido (7-foobar) segue viva" proc_alive "$P7B2"
check "close: processo sem caminho segue vivo"             proc_alive "$PSEM"
check "close: uma linha com a contagem e os pids"          grep -qxF "encerrei #7 foo: 2 processo(s) da worktree (pids $P7A $P7B)" <<<"$OUT"
check "close: linha [procs] no log da rodada"              grep -qF " [procs] close 7-foo: 2 processo(s) encerrado(s) (pids $P7A $P7B)" "$STATE/log"
check "close: a aba foi fechada"                           grep -qF 'tab close' "$FAKE/herdr.log"

CASE=simulacao; cenario "$CASE"
sw close 7-foo
check "sem --yes: lista o que encerraria, com os pids"     grep -qF "encerraria #7 foo: 2 processo(s) da worktree (pids $P7A $P7B)" <<<"$OUT"
check "sem --yes: nenhum processo morre"                   bash -c 'kill -0 "$1" && kill -0 "$2" && kill -0 "$3"' _ "$P7A" "$P7B" "$P8"
check "sem --yes: sem linha [procs]"                       bash -c '! grep -qF "[procs]" "$1" 2>/dev/null' _ "$STATE/log"

CASE=aba-sumiu; cenario "$CASE"
echo '{"result":{"tabs":[]}}' > "$FAKE/tabs.json"   # a aba já foi fechada à mão: os processos dela seguem órfãos
sw close 7-foo --yes
check "aba já fechada: encerra os processos da worktree"   bash -c '! kill -0 "$1" 2>/dev/null && ! kill -0 "$2" 2>/dev/null' _ "$P7A" "$P7B"
check "aba já fechada: a de outra worktree segue viva"     proc_alive "$P8"

CASE=tudo; cenario "$CASE"
sw close --all --yes
check "close --all: encerra os da sessão 7-foo"            bash -c '! kill -0 "$1" 2>/dev/null' _ "$P7A"
check "close --all: a worktree 8-bar não está nos spawned, segue viva" proc_alive "$P8"

CASE=vazio; round "$CASE"; wt_add 7-foo
sw close 7-foo --yes
check "sem processo: código 0 e sem linha de processos"    bash -c '[ "$1" -eq 0 ] && ! grep -qF "processo(s)" <<<"$2"' _ "$RC" "$OUT"
CASE=sem-worktree; round "$CASE"
sw close 7-foo --yes
check "sem worktree da sessão: código 0 e sem linha de processos" bash -c '[ "$1" -eq 0 ] && ! grep -qF "processo(s)" <<<"$2"' _ "$RC" "$OUT"

guarda_check
guarda_stop
check_end
