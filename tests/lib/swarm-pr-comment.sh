# Apoio dos tests/oute-swarm-pr-comment*.test.sh (#425, #906): instala em $BIN o `gh` falso do tema `pr-comment`.
# Para `source` depois de tests/lib/swarm.sh (usa BIN).
# gh falso do tema, no lugar do de swarm.sh: `api` (o oute-refcheck, GET) responde às issues de $FAKE/issues; `pr
# comment <n> --body-file <f>` anota e guarda o corpo em $FAKE/comentado-<n>.md. $FAKE/gh.down = gh fora do ar;
# $FAKE/gh.comment-fail = o comentário é recusado; `pr view` (a base do PR, #906) imprime $FAKE/base (padrão main), ou falha com $FAKE/gh.view-fail. (gh.down só derruba a leitura, `api`: o comentário segue.)
cat > "$BIN/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/gh.log"
case "$1" in
  api) [[ ! -e "$FAKE/gh.down" ]] || { echo "gh: HTTP 503" >&2; exit 1; }
       n="${2##*/}"; grep -qx "$n" "$FAKE/issues" 2>/dev/null || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
       echo "$n" ;;
  pr) [[ "${2:-}" != view ]] || { [[ ! -e "$FAKE/gh.view-fail" ]] || exit 1; cat "$FAKE/base" 2>/dev/null || echo main; exit 0; }
      [[ "${2:-}" == comment ]] || { echo "gh falso: sem suporte a '$*'" >&2; exit 1; }
      [[ ! -e "$FAKE/gh.comment-fail" ]] || { echo "gh falso: comentário recusado" >&2; exit 1; }
      cp "$5" "$FAKE/comentado-$3.md"
      echo "https://github.com/o/r/pull/$3#issuecomment-4242" ;;
  *) echo "gh falso: sem suporte a '$*'" >&2; exit 1 ;;
esac
SH
chmod +x "$BIN/gh"
