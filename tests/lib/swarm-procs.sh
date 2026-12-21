#!/usr/bin/env bash
# Apoio do tests/oute-swarm-procs.test.sh (#1005): worktree de verdade de uma sessão do repo da rodada e processos de
# teste com o caminho dela no comando. Para `source` depois de tests/lib/swarm.sh (usa TMP, REPO e check.sh).
# wt_add <slug>: cria a worktree <pasta do repo>-<slug> ao lado do repo (o repo ganha um commit vazio na primeira vez) e
#   põe o caminho em WT.
# proc_start <caminho> [ignora-term]: sobe um `bash -c` que dorme (read -t num fifo: nenhum processo filho com o mesmo comando) com <caminho> no
#   comando; põe o pid em PROC. Com `ignora-term`, ignora SIGTERM. Todos entram em PROCS para o proc_cleanup.
# proc_alive <pid>: 0 se o processo existe. proc_cleanup: mata pelo pid guardado o que sobrou (trap de saída do teste).
PROCS=()
wt_add() {
  local slug="$1"
  git -C "$REPO" rev-parse -q --verify HEAD >/dev/null 2>&1 \
    || git -C "$REPO" -c user.name=t -c user.email=t@example.test commit -q --allow-empty -m base
  WT="$(dirname "$REPO")/$(basename "$REPO")-$slug"
  git -C "$REPO" worktree add -q -b "sessao/$slug" "$WT" >/dev/null 2>&1
  return 0
}
proc_start() {
  local path="$1" ign="${2:-}" pre="" ff
  [[ "$ign" != ignora-term ]] || pre='trap "" TERM; '
  ff="$TMP/fifo.${#PROCS[@]}"; mkfifo "$ff"
  bash -c "${pre}"'read -r -t 120 <> "$1"; : "$0"' "$path" "$ff" >/dev/null 2>&1 &
  PROC=$!; PROCS+=("$PROC"); disown "$PROC" 2>/dev/null || true
  return 0
}
proc_alive() {
  local pid="$1"
  kill -0 "$pid" 2>/dev/null
  return $?
}
proc_cleanup() {
  local p
  for p in ${PROCS[@]+"${PROCS[@]}"}; do kill -KILL "$p" 2>/dev/null || true; done
  return 0
}
