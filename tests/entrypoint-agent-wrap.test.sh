#!/usr/bin/env bash
# Shims de claude/codex na frente do PATH (#931): o ~/.profile do Ubuntu carrega o ~/.bashrc e depois põe ~/.local/bin
# na frente, e no shell de login (`oute ssh`, `bash -l`) o agente do home vinha antes do shim. Roda de verdade a
# agent_wrap_rc do docker/entrypoint.sh (extraída por sed) num HOME temporário com o .bashrc e o .profile no layout do
# Ubuntu e confere a primeira entrada do PATH por tipo de shell. O agent-wrap é o docker/agent-wrap.sh do repo, pelo
# OUTE_AGENT_WRAP. Sem Docker, sem rede.
# Prova vermelha (corpo do PR): base = a linha só no .bashrc: o shell de login fica com ~/.local/bin na frente.
# Uso: tests/entrypoint-agent-wrap.test.sh   (sai != 0 se algo falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"

eval "$(sed -n '/^agent_wrap_rc() {/,/^}/p' "$ROOT/docker/entrypoint.sh")"
export OUTE_AGENT_WRAP="$ROOT/docker/agent-wrap.sh"
SHIMS=/usr/local/lib/oute/shims

# skel_ubuntu <home>: .bashrc (sai cedo se não é interativo) e .profile como o Ubuntu traz, com ~/.local/bin no fim
skel_ubuntu() {
  local home="$1"
  mkdir -p "$home/.local/bin"
  printf '%s\n' '# ~/.bashrc' 'case $- in' '    *i*) ;;' '      *) return;;' 'esac' 'HISTSIZE=1000' > "$home/.bashrc"
  printf '%s\n' '# ~/.profile' 'if [ -n "$BASH_VERSION" ]; then' '    if [ -f "$HOME/.bashrc" ]; then' \
    '        . "$HOME/.bashrc"' '    fi' 'fi' 'if [ -d "$HOME/.local/bin" ] ; then' '    PATH="$HOME/.local/bin:$PATH"' 'fi' \
    > "$home/.profile"
  return 0
}
# primeiro <home> <modo>: primeira entrada do PATH no shell do modo dado (env -i: só HOME e PATH)
primeiro() {
  local home="$1" modo="$2" probe='printf %s "${PATH%%:*}"'
  case "$modo" in
    login) env -i HOME="$home" PATH="/usr/bin:/bin" bash -lc "$probe" </dev/null ;;
    login-interativo) env -i HOME="$home" PATH="/usr/bin:/bin" bash -lic "$probe" </dev/null 2>/dev/null ;;
    interativo) env -i HOME="$home" PATH="/usr/bin:/bin" bash -ic "$probe" </dev/null 2>/dev/null ;;
    *) echo "modo desconhecido: $modo" >&2; return 1 ;;
  esac
  return 0
}

# ---------------------------------------------------------------- base: a linha só no .bashrc (antes da #931)
H="$TMP/base"; mkdir -p "$H"; skel_ubuntu "$H"
printf '\n%s\n' "[ -f $OUTE_AGENT_WRAP ] && . $OUTE_AGENT_WRAP" >> "$H/.bashrc"
check "base: no login interativo o ~/.local/bin fica na frente (o defeito)" [ "$(primeiro "$H" login-interativo)" = "$H/.local/bin" ]

# ---------------------------------------------------------------- com a agent_wrap_rc
H="$TMP/novo"; mkdir -p "$H"; skel_ubuntu "$H"
HOME="$H" agent_wrap_rc
check "login (bash -lc, o docker exec): shims na frente"      [ "$(primeiro "$H" login)" = "$SHIMS" ]
check "login interativo (oute ssh): shims na frente"          [ "$(primeiro "$H" login-interativo)" = "$SHIMS" ]
check "interativo sem login (pane do herdr): shims na frente" [ "$(primeiro "$H" interativo)" = "$SHIMS" ]
check "a linha vai no fim do .profile"                        bash -c 'tail -n1 "$1" | grep -qF "$2"' _ "$H/.profile" "$OUTE_AGENT_WRAP"
check "a linha vai no fim do .bashrc"                         bash -c 'tail -n1 "$1" | grep -qF "$2"' _ "$H/.bashrc" "$OUTE_AGENT_WRAP"

HOME="$H" agent_wrap_rc
check "segunda subida: uma linha só em cada arquivo" bash -c '[ "$(grep -cF "$3" "$1")" -eq 1 ] && [ "$(grep -cF "$3" "$2")" -eq 1 ]' \
  _ "$H/.profile" "$H/.bashrc" "$OUTE_AGENT_WRAP"

# home antigo: a linha já estava no .bashrc (entrypoint anterior), falta no .profile
H="$TMP/antigo"; mkdir -p "$H"; skel_ubuntu "$H"
printf '\n%s\n' "[ -f $OUTE_AGENT_WRAP ] && . $OUTE_AGENT_WRAP" >> "$H/.bashrc"
HOME="$H" agent_wrap_rc
check "home antigo: .bashrc segue com uma linha" [ "$(grep -cF "$OUTE_AGENT_WRAP" "$H/.bashrc")" -eq 1 ]
check "home antigo: login interativo com os shims na frente" [ "$(primeiro "$H" login-interativo)" = "$SHIMS" ]

check_end
