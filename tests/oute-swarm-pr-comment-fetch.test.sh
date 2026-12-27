#!/usr/bin/env bash
# Testes do oute-swarm, tema: `pr-comment-fetch`, o `git fetch origin <base>` antes do oute-refcheck (#906).
# Um clone desatualizado marcava o SHA do squash como `commit não existe`. Aqui há uma origem de verdade (repo bare local)
# e um clone que fica para trás; o oute-refcheck é o real e o gh é o falso de tests/lib/swarm-pr-comment.sh.
# Uso: tests/oute-swarm-pr-comment-fetch.test.sh   (sai != 0 se algum caso falhar)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWARM="${SWARM:-$ROOT/docker/oute-swarm}"
TMP="$(mktemp -d)"; trap 'guarda_stop; rm -rf "${TMP:?}"' EXIT
. "$ROOT/tests/lib/check.sh"
. "$ROOT/tests/lib/otlp.sh"
guarda_start "$TMP/guarda"
rcv_stop
. "$ROOT/tests/lib/swarm.sh"
ln -s "$ROOT/docker/oute-refcheck" "$BIN/oute-refcheck"
export OUTE_REFCHECK_REPO=o/r
. "$ROOT/tests/lib/swarm-pr-comment.sh"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# #1008: o SHA do squash vem das datas dos commits. Com o relógio, ele mudava a cada segundo, e em ~1,5% dos segundos o
# prefixo de 9 caracteres saía só com dígitos: o oute-refcheck só confere SHA com letra e dígito (docker/oute-refcheck:152,
# "evita número puro"), então o squash não era conferido e "sem origem"/"sem base" não eram recusados. Datas fixas
# (T_UM, T_SQ) dão sempre o mesmo SHA, com letra e dígito. T_DIG: data que dá prefixo só de dígitos (achada por busca).
T_UM=1766000000; T_SQ=1766000001; T_DIG=1766000063
# gclone <caso> [data do squash]: origem bare com um commit em main e um clone em $TMP/<caso>/clone; o clone fica na pasta da execução
gclone() {
  local caso="$1" d="$TMP/$1" tsq="${2:-$T_SQ}"
  export GIT_AUTHOR_DATE="$T_UM +0000" GIT_COMMITTER_DATE="$T_UM +0000"
  round "$caso"
  mkdir -p "$d"
  git init -q --bare -b main "$d/origem.git"
  git clone -q "$d/origem.git" "$d/clone" 2>/dev/null
  git -C "$d/clone" checkout -q -b main 2>/dev/null
  git -C "$d/clone" commit -q --allow-empty -m um
  git -C "$d/clone" push -q origin main
  # um commit novo na origem (o squash do merge), que o clone ainda não tem
  git clone -q "$d/origem.git" "$d/outro" 2>/dev/null
  export GIT_AUTHOR_DATE="$tsq +0000" GIT_COMMITTER_DATE="$tsq +0000"
  git -C "$d/outro" commit -q --allow-empty -m squash
  git -C "$d/outro" push -q origin main
  SQUASH="$(git -C "$d/outro" rev-parse HEAD)"
  printf '5\n' > "$FAKE/issues"
  printf 'Squash %s do #5.\n' "${SQUASH:0:9}" > "$d/texto.md"
  return 0
}
# swc <caso>: `pr-comment 12` rodado dentro do clone do caso
swc() {
  local caso="$1"
  cd "$TMP/$caso/clone" || return 1
  sw pr-comment 12 --body-file "$TMP/$caso/texto.md"
  cd "$ROOT" || return 1
  return 0
}

# 1. clone desatualizado: o fetch traz o SHA do squash e o comentário sai
CASE=atrasado; gclone "$CASE"
check "atrasado: o prefixo do squash tem letra e dígito (senão o refcheck não o confere, #1008)" bash -c '[[ "${1:0:9}" == *[a-f]* && "${1:0:9}" == *[0-9]* ]]' _ "$SQUASH"
check "atrasado: o clone ainda não tem o squash (pré-condição)" bash -c '! git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null' _ "$TMP/$CASE/clone" "$SQUASH"
swc "$CASE"
check "atrasado: código 0"                                  [ "$RC" -eq 0 ]
check "atrasado: comentou"                                  [ -e "$FAKE/comentado-12.md" ]
check "atrasado: o SHA conferiu ok"                         grep -qE '2 referências: 2 ok|[0-9]+ referências: [0-9]+ ok' <<<"$ERR"
check "atrasado: o gh leu a base do PR 12"                  grep -qF 'pr view 12 --json baseRefName' "$FAKE/gh.log"

# 2. a base do PR não é main: o fetch pede essa base
CASE=outrabase; gclone "$CASE"
git -C "$TMP/$CASE/outro" checkout -q -b rel
git -C "$TMP/$CASE/outro" commit -q --allow-empty -m rel
git -C "$TMP/$CASE/outro" push -q origin rel
SQUASH="$(git -C "$TMP/$CASE/outro" rev-parse HEAD)"
printf 'Squash %s do #5.\n' "${SQUASH:0:9}" > "$TMP/$CASE/texto.md"; echo rel > "$FAKE/base"
swc "$CASE"
check "outra base: código 0 e comentou"                     bash -c '[ "$1" -eq 0 ] && [ -e "$2/comentado-12.md" ]' _ "$RC" "$FAKE"

# 3. SHA que não existe na origem: o fetch não inventa commit, segue recusado (código 1)
CASE=inexistente; gclone "$CASE"
printf 'Squash abcdef0123 do #5.\n' > "$TMP/$CASE/texto.md"
swc "$CASE"
check "inexistente: código 1 e nada comentado"              bash -c '[ "$1" -eq 1 ] && [ ! -e "$2/comentado-12.md" ]' _ "$RC" "$FAKE"
check "inexistente: o refcheck diz commit não existe"        grep -qF 'commit não existe' <<<"$ERR"

# 4. fetch falha (origem sumiu): avisa no stderr e o refcheck decide (SHA já local passa; o do squash, não)
CASE=semorigem; gclone "$CASE"
mv "$TMP/$CASE/origem.git" "$TMP/$CASE/origem-fora.git"
swc "$CASE"
check "sem origem: avisa que o fetch falhou"                grep -qF 'git fetch origin main falhou' <<<"$ERR"
check "sem origem: o squash segue recusado, código 1"       bash -c '[ "$1" -eq 1 ] && [ ! -e "$2/comentado-12.md" ]' _ "$RC" "$FAKE"
CASE=semorigem-local; gclone "$CASE"
mv "$TMP/$CASE/origem.git" "$TMP/$CASE/origem-fora.git"
printf 'Ver #5 e %s.\n' "$(git -C "$TMP/$CASE/clone" rev-parse --short=9 HEAD)" > "$TMP/$CASE/texto.md"
swc "$CASE"
check "sem origem, SHA local: o fetch falho não impede o comentário" bash -c '[ "$1" -eq 0 ] && [ -e "$2/comentado-12.md" ]' _ "$RC" "$FAKE"

# 5. gh pr view falha: sem base, nenhum fetch e nenhum aviso de fetch; o refcheck segue como antes
CASE=semview; gclone "$CASE"; : > "$FAKE/gh.view-fail"
swc "$CASE"
check "sem base: nenhum fetch tentado (clone segue sem o squash)" bash -c '! git -C "$1" cat-file -e "$2^{commit}" 2>/dev/null' _ "$TMP/$CASE/clone" "$SQUASH"
check "sem base: recusado pelo refcheck, código 1"          [ "$RC" -eq 1 ]
check "sem base: sem aviso de fetch"                        bash -c '! grep -qF "git fetch" <<<"$1"' _ "$ERR"

# 6. base com forma de opção não vira argumento do git
CASE=basehostil; gclone "$CASE"; echo '--upload-pack=touch /tmp/x' > "$FAKE/base"
swc "$CASE"
check "base hostil: nenhum fetch, sem aviso de fetch"       bash -c '! grep -qF "git fetch" <<<"$1"' _ "$ERR"

# 7. a causa da instabilidade (#1008): prefixo do squash só com dígitos não é conferido pelo refcheck (limite conhecido),
# então um squash que o clone não tem passa e o comentário sai. É por isso que os casos acima fixam as datas.
CASE=soDigitos; gclone "$CASE" "$T_DIG"; : > "$FAKE/gh.view-fail"
check "só dígitos: o prefixo do squash é só de dígitos (pré-condição)" bash -c '[[ "${1:0:9}" =~ ^[0-9]{9}$ ]]' _ "$SQUASH"
swc "$CASE"
check "só dígitos: o refcheck não confere o SHA e o comentário sai (código 0)" bash -c '[ "$1" -eq 0 ] && [ -e "$2/comentado-12.md" ]' _ "$RC" "$FAKE"

check_end
