#!/usr/bin/env bash
# Testes do oute-swarm, tema: o `watch` e o PR ainda não pronto (#977): `[ci] … verde` só com um check que não seja de
# revisor externo, e sessão parada (idle/done) com o PR em rascunho (isDraft) não é anunciada como pronta; blocked é (#995).
# Bash puro, sem herdr, gh nem rede de verdade (dublês e apoio em tests/lib/swarm.sh e tests/lib/swarm-watch.sh).
# Uso: tests/oute-swarm-watch-ci.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/otlp.sh"
guarda_start "$TMP/guarda"
rcv_stop
. "$ROOT/tests/lib/swarm.sh"
. "$ROOT/tests/lib/swarm-watch.sh"

A=aaaaaaa1111111111111111111111111111111aa
ci_events() { log_events | grep -F "[ci]" || true; return 0; }
# ck <nome> [<conclusão>]: um check do head
ck() {
  local name="$1" c="${2:-SUCCESS}"
  printf '{"name":"%s","conclusion":"%s","completedAt":"2026-06-01T00:05:00Z"}' "$name" "$c"
  return 0
}

# 1. só o revisor externo passou (CodeRabbit, o workflow CI ainda não registrou check): nenhuma linha `verde`
CASE=so-revisor; round "$CASE"
cat > "$FAKE/on-sleep-1" <<SH
fake-pr $A OPEN '[$(ck CodeRabbit)]'
SH
cat > "$FAKE/on-sleep-2" <<SH
cp "\$STATE/log" "\$FAKE/log.p2" 2>/dev/null || : > "\$FAKE/log.p2"
fake-pr $A OPEN '[$(ck CodeRabbit),$(ck checks)]'
SH
echo : > "$FAKE/on-sleep-3"
watch
check "só revisor: código 0"                             [ "$RC" -eq 0 ]
check "só revisor: nenhum verde enquanto só ele passou"  [ -z "$(grep -F 'verde' "$FAKE/log.p2")" ]
check "só revisor: o verde sai quando o CI passa"        [ "$(ci_events)" == "[ci] PR #12 · verde (head aaaaaaa): CodeRabbit, checks" ]

# 2. revisor pulado (SKIPPED) e mais nenhum check: também não é verde; nome em outra caixa vale igual
CASE=revisor-pulado; round "$CASE"
cat > "$FAKE/on-sleep-1" <<SH
fake-pr $A OPEN '[$(ck coderabbit SKIPPED)]'
SH
echo : > "$FAKE/on-sleep-2"
watch
check "revisor pulado: nenhuma linha de CI"              [ -z "$(ci_events)" ]

# 3. sem revisor: o caso de antes continua (todos passam = uma linha)
CASE=sem-revisor; round "$CASE"
cat > "$FAKE/on-sleep-1" <<SH
fake-pr $A OPEN '[$(ck checks),$(ck lint)]'
SH
echo : > "$FAKE/on-sleep-2"
watch
check "sem revisor: uma linha verde"                     [ "$(ci_events)" == "[ci] PR #12 · verde (head aaaaaaa): checks, lint" ]

# 4. revisor passou e o CI do repo falhou: sem verde, falha por check como antes
CASE=revisor-falha; round "$CASE"
cat > "$FAKE/on-sleep-1" <<SH
fake-pr $A OPEN '[$(ck CodeRabbit),$(ck checks FAILURE)]'
SH
echo : > "$FAKE/on-sleep-2"
watch
check "revisor e falha: só a linha de falha"             [ "$(ci_events)" == "[ci] PR #12 · checks: fail" ]

# 5. PR em rascunho com a sessão parada: o [sessao] vai só ao log (não acorda o dispatcher); depois sai de rascunho
CASE=rascunho; dround "$CASE"; ag working   # dispatcher ocupado: a fila fica no arquivo
cat > "$FAKE/on-sleep-1" <<SH
fake-tabs done
fake-pr $A OPEN '[]' true
SH
cat > "$FAKE/on-sleep-2" <<'SH'
cp "$STATE/log" "$FAKE/log.p2" 2>/dev/null || : > "$FAKE/log.p2"
SH
cat > "$FAKE/on-sleep-3" <<SH
fake-pr $A OPEN '[]' false
SH
echo : > "$FAKE/on-sleep-4"
wd
check "rascunho: código 0"                               [ "$RC" -eq 0 ]
check "rascunho: sessão parada só no log, marcada"       grep -qF "[sessao] #7 foo: done (PR #12 open, em rascunho)" "$FAKE/log.p2"
check "rascunho: não entra na fila do dispatcher"        [ "$(grep -c 'em rascunho' "$STATE/watch.queue")" -eq 0 ]
check "rascunho: sem [sessao] pronto antes de sair"      [ -z "$(grep -F '[sessao]' "$FAKE/log.p2" | grep -vF 'em rascunho')" ]
check "rascunho: sai de rascunho, a sessão é anunciada"  logged "[sessao] #7 foo: done (PR #12 open, saiu de rascunho)"
check "rascunho: o aviso de saída entra na fila"         [ "$(grep -c 'done (PR #12 open, saiu de rascunho)' "$STATE/watch.queue")" -eq 1 ]

# 5b. PR em rascunho com a sessão blocked (#995): blocked pede o Bardi, então o [sessao] entra na fila mesmo em rascunho
CASE=rascunho-blocked; dround "$CASE"; ag working
cat > "$FAKE/on-sleep-1" <<SH
fake-tabs blocked
fake-pr $A OPEN '[]' true
SH
echo : > "$FAKE/on-sleep-2"
wd
check "rascunho blocked: código 0"                       [ "$RC" -eq 0 ]
check "rascunho blocked: [sessao] no log, marcado"       logged "[sessao] #7 foo: blocked (PR #12 open, em rascunho)"
check "rascunho blocked: entra na fila do dispatcher"    [ "$(grep -c '\[sessao\] #7 foo: blocked (PR #12 open, em rascunho)$' "$STATE/watch.queue")" -eq 1 ]

# 6. PR fora de rascunho desde o início: o [sessao] sai como sempre
CASE=pronto; dround "$CASE"; ag working
cat > "$FAKE/on-sleep-1" <<SH
fake-tabs done
fake-pr $A OPEN '[]' false
SH
echo : > "$FAKE/on-sleep-2"
wd
check "pronto: [sessao] normal na fila"                   [ "$(grep -c '\[sessao\] #7 foo: done (PR #12 open)$' "$STATE/watch.queue")" -eq 1 ]

guarda_check
guarda_stop   # sem isto o receptor da guarda fica órfão e segura a saída do teste (#995)
check_end
