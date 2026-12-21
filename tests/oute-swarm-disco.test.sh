#!/usr/bin/env bash
# Testes do oute-swarm, tema: disco do container (#907): aviso do spawn quando o /workspace tem pouco espaço livre e limpeza das
# pastas tmp.* do /tmp no fechamento da rodada.
# Bash puro, sem herdr, gh nem rede de verdade (dublês e apoio em tests/lib/swarm.sh). Temas em arquivos separados (#425).
# Uso: tests/oute-swarm-disco.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/otlp.sh"
guarda_start "$TMP/guarda"
rcv_stop   # sem receptor neste arquivo (#815)
. "$ROOT/tests/lib/swarm.sh"

CFG="$TMP/swarm.toml"
export OUTE_SWARM_CONFIG="$CFG"
printf 'disk_min_free_mb = 1000\ntmp_max_age_h = 2\n' > "$CFG"

# ---------------------------------------------------------------- aviso no spawn
CASE=disco-baixo; round "$CASE"
OUTE_SWARM_DISK_FREE_MB=999 MAX=20 sw spawn 20-baixo "instrução"
check "disco baixo: aviso em stderr com o livre e o limite" grep -qF 'oute-swarm: aviso: o /workspace tem 999 MB livres, abaixo de 1000 MB' <<<"$(sed 's|o [^ ]*sem-disco|o /workspace|' <<<"$ERR")"
check "disco baixo: não bloqueia (código 0, sessão aberta)" bash -c '[ "$1" -eq 0 ] && grep -q "^20-baixo " "$2"' _ "$RC" "$STATE/spawned"
check "disco baixo: linha [disco] no log da rodada"        grep -qF ' [disco] spawn 20-baixo: 999 MB livres' "$STATE/log"
CASE=disco-igual; round "$CASE"
OUTE_SWARM_DISK_FREE_MB=1000 MAX=20 sw spawn 21-igual "instrução"
check "livre igual ao limite: sem aviso de disco, sessão aberta" bash -c '[ "$1" -eq 0 ] && ! grep -qF "MB livres" <<<"$2" && grep -q "^21-igual " "$3"' _ "$RC" "$ERR" "$STATE/spawned"
check "livre igual ao limite: sem linha [disco]"           bash -c '! grep -qF "[disco]" "$1"' _ "$STATE/log"
CASE=disco-padrao; round "$CASE"; rm -f "${CFG:?}"
OUTE_SWARM_DISK_FREE_MB=2047 MAX=20 sw spawn 22-padrao "instrução"
check "sem o campo (ou o arquivo): limite 2048"            grep -qF 'abaixo de 2048 MB' <<<"$ERR"
printf 'disk_min_free_mb = 1000\ntmp_max_age_h = 2\n' > "$CFG"
CASE=disco-semmedida; round "$CASE"
MAX=20 sw spawn 23-sem "instrução"
check "pasta sem medida (df falha): sem aviso de disco, sessão aberta" bash -c '[ "$1" -eq 0 ] && ! grep -qF "MB livres" <<<"$2" && grep -q "^23-sem " "$3"' _ "$RC" "$ERR" "$STATE/spawned"
CASE=disco-real; round "$CASE"
OUTE_SWARM_DISK_PATH="$TMP" MAX=20 sw spawn 24-real "instrução"   # df de verdade numa pasta que existe
check "df de verdade: não quebra o spawn"                  [ "$RC" -eq 0 ]
check "config/swarm.toml do repo: disk_min_free_mb e tmp_max_age_h" bash -c 'grep -qE "^disk_min_free_mb = [0-9]+" "$1" && grep -qE "^tmp_max_age_h = [0-9]+" "$1"' _ "$ROOT/config/swarm.toml"

# ---------------------------------------------------------------- limpeza do /tmp no close --all --yes
T="$TMP/tmpdir"; mkdir -p "$T"; export OUTE_SWARM_TMP="$T"
velha() { local nome="$1"; mkdir -p "$T/$nome/.cache"; touch "$T/$nome/.cache/x"; touch -d "5 hours ago" "$T/$nome" "$T/$nome/.cache" "$T/$nome/.cache/x"; return 0; }
velha tmp.velha1; velha tmp.velha2; velha outra-velha
mkdir -p "$T/tmp.nova"; mkdir -p "$T/tmp.limite"; touch -d '110 minutes ago' "$T/tmp.limite"
: > "$T/tmp.arquivo"; touch -d '5 hours ago' "$T/tmp.arquivo"
mkdir -p "$T/tmp.viva/sub/fundo"; touch "$T/tmp.viva/sub/fundo/recente"; touch -d '5 hours ago' "$T/tmp.viva/sub/fundo" "$T/tmp.viva/sub" "$T/tmp.viva"   # só o arquivo dentro é novo
mkdir -p "$TMP/alvo"; echo vivo > "$TMP/alvo/f"; ln -s "$TMP/alvo" "$T/tmp.link"
CASE=limpa; round "$CASE"; : > "$STATE/spawned"
sw close --all --yes
check "close: código 0"                                    [ "$RC" -eq 0 ]
check "close: remove tmp.* velhas, com o .cache"           test ! -e "$T/tmp.velha1" -a ! -e "$T/tmp.velha2"
check "close: diz quantas removeu"                         grep -qF 'limpeza do' <<<"$OUT"
check "close: conta 2 pastas"                              grep -qF ': 2 pasta(s) tmp.*' <<<"$OUT"
check "close: linha [tmp] no log"                          grep -qF ' [tmp] 2 pasta(s) tmp.* com mais de 2h' "$STATE/log"
check "close: pasta tmp.* nova fica"                       test -d "$T/tmp.nova"
check "close: pasta tmp.* dentro da idade (110 min < 2h) fica" test -d "$T/tmp.limite"
check "close: pasta velha com arquivo recente em subpasta fica (sessão viva)" test -f "$T/tmp.viva/sub/fundo/recente"
check "close: pasta velha sem o prefixo tmp. fica"         test -d "$T/outra-velha"
check "close: arquivo tmp.* (não pasta) fica"              test -f "$T/tmp.arquivo"
check "close: link simbólico fica, e o alvo dele também"   bash -c '[ -L "$1/tmp.link" ] && [ -f "$2/alvo/f" ]' _ "$T" "$TMP"
CASE=limpa2; round "$CASE"; : > "$STATE/spawned"
sw close --all --yes
check "segunda rodada, nada a limpar: sem linha de limpeza" bash -c '! grep -qF "limpeza do" <<<"$1" && ! grep -qF "[tmp]" "$2"' _ "$OUT" "$STATE/log"
CASE=limpa3; round "$CASE"; : > "$STATE/spawned"; velha tmp.velha3
sw close --all
check "close sem --yes (simulação): não limpa"             test -d "$T/tmp.velha3"
export OUTE_SWARM_TMP="$TMP/nao-existe"
CASE=limpa4; round "$CASE"; : > "$STATE/spawned"
sw close --all --yes
check "pasta do /tmp ausente: o close segue, código 0"     [ "$RC" -eq 0 ]
guarda_check
guarda_stop
check_end
