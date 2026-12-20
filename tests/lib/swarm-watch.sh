# Apoio dos testes do `watch` do oute-swarm (oute-swarm-watch*.test.sh), para `source` depois do tests/lib/swarm.sh (precisa de $BIN).
# fake-pr <sha do head> [<estado>] [<checks do head, JSON>] [<isDraft: true|false>]: PR #12 da issue #7 no repo da rodada (usável nos ganchos)
cat > "$BIN/fake-pr" <<'SH'
#!/usr/bin/env bash
jq -n --arg h "$1" --arg s "${2:-OPEN}" --argjson c "${3:-[]}" --argjson d "${4:-false}" '[{number: 12, headRefName: "feat/7-foo", headRefOid: $h,
  state: $s, isDraft: $d, mergeable: "MERGEABLE", createdAt: "2026-06-01T00:00:00Z", url: "https://github.com/x/y/pull/12",
  statusCheckRollup: $c}]' > "$FAKE/prs-repo.json"
SH
chmod +x "$BIN/fake-pr"
