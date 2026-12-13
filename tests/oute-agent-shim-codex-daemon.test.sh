#!/usr/bin/env bash
# Aviso do shim sobre o processo de fundo do Codex em outra versão (#931): o `codex` atualizado se conectava ao
# app-server-daemon antigo e a sessão caía com "Disconnected". Roda o docker/shims/oute-agent-shim de verdade, fora de
# repo git e sem terminal (passa direto ao binário), com um `codex` falso no home e a lista de processos falsa
# (OUTE_CODEX_PS). Confere o aviso em stderr, os PIDs, e que o agente abre do mesmo jeito. Sem Docker, sem rede.
# Uso: tests/oute-agent-shim-codex-daemon.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"

SHIMS="$TMP/shims"; SYS="$TMP/sys"; H="$TMP/home"
mkdir -p "$SHIMS" "$SYS" "$H/.local/bin"
# PATH do sistema sem claude/codex/pi (a máquina do teste pode ter algum)
for f in /usr/bin/* /bin/*; do
  case "${f##*/}" in
    claude|codex|pi) continue ;;
    *) ;;
  esac
  [[ -e "$SYS/${f##*/}" ]] || ln -s "$f" "$SYS/${f##*/}"
done
for a in claude codex; do ln -s "$ROOT/docker/shims/oute-agent-shim" "$SHIMS/$a"; done
# codex falso: --version como o de verdade; fora isso, só diz que rodou
printf '%s\n' '#!/bin/sh' 'if [ "$1" = --version ]; then echo "codex-cli 0.177.4"; else echo codex-home; fi' > "$H/.local/bin/codex"
printf '%s\n' '#!/bin/sh' 'echo claude-home' > "$H/.local/bin/claude"
chmod +x "$H/.local/bin/codex" "$H/.local/bin/claude"

# ps_falso <linhas…>: grava um "ps" que imprime as linhas dadas (pid args)
ps_falso() {
  local f="$TMP/ps"
  printf '#!/bin/sh\n' > "$f"
  for l in "$@"; do printf 'echo %q\n' "$l" >> "$f"; done
  chmod +x "$f"
  return 0
}
# roda <agente>: o shim fora de repo e sem terminal; stdout em $OUT, stderr em $ERR
roda() {
  local agent="$1"
  OUT="$(cd "$TMP" && HOME="$H" OUTE_CODEX_PS="$TMP/ps" PATH="$SHIMS:$H/.local/bin:$SYS" "$SHIMS/$agent" </dev/null 2>"$TMP/err")"; RC=$?
  ERR="$(cat "$TMP/err")"
  return 0
}
D=/home/oute/.codex/packages/app-server-daemon/releases

ps_falso "13240 $D/0.162.1-aarch64-unknown-linux-musl/bin/codex app-server --listen unix:// --managed-daemon" \
  "13273 $D/0.162.1-aarch64-unknown-linux-musl/bin/codex app-server daemon pid-update-loop" "1 /sbin/init"
roda codex
check "daemon antigo: o codex abre do mesmo jeito"      bash -c '[ "$1" -eq 0 ] && [ "$2" = codex-home ]' _ "$RC" "$OUT"
check "daemon antigo: avisa as duas versões"            grep -qF 'está na 0.162.1 e o codex na 0.177.4' <<<"$ERR"
check "daemon antigo: dá o kill com os dois PIDs"       grep -qF 'kill 13240 13273' <<<"$ERR"

ps_falso "500 $D/0.177.4-aarch64-unknown-linux-musl/bin/codex app-server --listen unix:// --managed-daemon"
roda codex
check "daemon na mesma versão: sem aviso"               bash -c '[ -z "$1" ] && [ "$2" = codex-home ]' _ "$ERR" "$OUT"

ps_falso "1 /sbin/init" "77 bash"
roda codex
check "sem daemon: sem aviso"                           bash -c '[ -z "$1" ] && [ "$2" = codex-home ]' _ "$ERR" "$OUT"

ps_falso "13240 $D/0.162.1-aarch64-unknown-linux-musl/bin/codex app-server --listen unix:// --managed-daemon"
roda claude
check "claude não olha o daemon do Codex"               bash -c '[ -z "$1" ] && [ "$2" = claude-home ]' _ "$ERR" "$OUT"

check_end
