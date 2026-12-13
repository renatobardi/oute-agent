---
name: oute-aidlc-ship-release
description: Checklist de release do oute-agent antes do Bardi rodar scripts/release. Use quando pedirem para preparar ou conferir uma release, perguntarem se o que entrou na main precisa de release ou qual versão usar.
---

# oute-aidlc-ship-release

Fase: `ship` (AI-DLC, ADR-07) · Outcome: release conferida, com versão proposta e o comando pronto · Gate: o Bardi roda `scripts/release`, faz o push da tag e o deploy.

Você **confere e propõe**; a release é do Bardi. Nada aqui roda `scripts/release`, cria tag, faz push na `main` nem edita `VERSION` (quem muda `VERSION`, monta a seção da versão no `CHANGELOG.md` e apaga os fragmentos de `changelog.d/` é o `scripts/release`). Correção que o checklist achar vira PR à parte, pelo fluxo normal.

Trabalhe numa worktree própria, na `main` atualizada (`git fetch --tags origin`, `git switch --detach origin/main`). Os passos são em ordem; cada um termina num item do relatório (passo 7).

## 1. Ponto de partida

- `LAST="$(git describe --tags --abbrev=0 origin/main)"` é a última release; `VERSION` tem que ser igual a `LAST` sem o `v`. Diferente: pare e reporte (release pela metade ou `VERSION` editado à mão).
- `git log --oneline "$LAST"..origin/main` lista o que entra. Vazio: não há release a fazer; reporte e pare.

Feito quando: `LAST`, `VERSION` e a lista de commits estão anotados.

## 2. Precisa de release?

Precisa quando algum arquivo que **entra na imagem** mudou desde `LAST`:

```bash
git diff --name-only "$LAST"..origin/main
```

- **Entra na imagem:** `docker/Dockerfile` e todo arquivo de um `COPY` dele (leia os `COPY` do `Dockerfile` da `main`, não uma lista de memória: hoje `docker/entrypoint.sh`, `docker/addons-link`, `docker/oute-*`, `docker/*.md` copiados, `docker/agent-wrap.sh`, `docker/shims/`, `docker/codex_config.py`, `scripts/oute-secrets.sh`, `config/ssh/sshd_config`).
- **Não entra (só `git pull` + `oute down/up`):** `scripts/oute`, `config/` (fora o `sshd_config`), `docker/compose.yaml`, `addons/`, `tests/`, `docs/`, `.github/`, `README.md`, `AGENTS.md`, `CONTEXT.md`.

Feito quando: cada arquivo do diff está num dos dois grupos e a resposta é **sim** (com os arquivos que obrigam) ou **não**.

Resposta **não**: o deploy é `git pull` + `oute down/up` nos hosts, sem versão nova. Pule para o passo 7 (sem os passos 4 a 6, salvo a tabela do seletor do passo 6, que vale também para mudança só de config) e recomende isso.

## 3. CHANGELOG: fragmentos de `changelog.d/`

As entradas da release vêm dos fragmentos `changelog.d/<issue>-<slug>.md` da `main` (#121), mais o que ainda estiver escrito direto no `[Unreleased]` do `CHANGELOG.md` (PR aberto antes da #121). O `scripts/release` junta tudo na seção da versão, por subseção, e apaga os fragmentos. Veja o que ele montaria:

```bash
scripts/changelog check
```

Saída diferente de 0 (fragmento inválido: o arquivo e a linha vêm na mensagem) é achado que **bloqueia** a release: o `scripts/release` para no mesmo ponto. Com saída 0, cruze a seção impressa com os commits do passo 1:

- **Cobertura:** todo commit com mudança visível (tudo que não é só teste, CI ou texto interno) tem uma entrada. Mapeie pelo número do PR/issue no assunto do commit (`(#n)`). Commit sem entrada é achado.
- **Coerência:** entrada que diz "precisa de release" tem arquivo de imagem no diff, e vice-versa; entrada que diz "sem release" não cita arquivo de imagem.
- **Forma:** cada entrada na subseção certa (`### Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`; o `check` já recusa as outras) e com o número da issue.
- **Nada fora do lugar:** nenhuma entrada do período caiu dentro de uma seção já lançada (`## [x.y.z]`): `git diff "$LAST"..origin/main -- CHANGELOG.md` só mexe no `[Unreleased]`, ou sai vazio.

Feito quando: cada commit do passo 1 está marcado como "com entrada", "sem entrada (achado)" ou "sem mudança visível".

## 4. Versão proposta

Siga o padrão das últimas seções do `CHANGELOG.md`: o normal é subir o **patch** (`0.7.24` → `0.7.25`). Proponha outro salto só com motivo escrito (quebra de compatibilidade da imagem, do `.env` ou do `scripts/oute`) e deixe a escolha para o Bardi. Confira que a tag não existe: `git rev-parse -q --verify "refs/tags/v<nova>"` sem saída.

Feito quando: há uma versão proposta e a tag dela está livre.

## 5. Pré-condições do `scripts/release`

O script recusa sem estas; confira antes, na `main`:

- scripts executáveis: `bash scripts/exec-files | while read -r f; do [[ "$(git ls-files -s -- "$f" | cut -d' ' -f1)" == 100755 ]] || echo "$f"; done` sem saída;
- `grep -q '^## \[Unreleased\]' CHANGELOG.md`;
- `scripts/changelog check` sai 0 (passo 3).

À parte (o script não confere): CI `pr` verde no PR de cada commit do passo 1 (`gh pr checks <n>`).

Feito quando: as três pré-condições e o CI dos PRs estão ok ou o que falhou está no relatório.

## 6. Versões fixas de claude e codex, tabela do seletor e preços

A reserva de claude/codex na imagem tem versão fixa e sha256 em `ARG`s do `docker/Dockerfile` (#200, #199, adendo do ADR-01). O build recusa sha256 errado, e versão que o npm ainda não serve derruba o CI `image` e deixa a tag sem imagem (foi o que aconteceu na `v0.7.26`). Confira na `main`:

```bash
scripts/agent-pins
```

- Linha `DIFERENTE` (sha256 que não bate com o publicado, versão fora do npm): achado que **bloqueia** a release até um PR corrigir os `ARG`s.
- Tudo `ok`: a release pode sair com essas versões. A última linha mostra as mais recentes; se estiverem à frente, diga quanto e proponha (não exija) um PR de bump antes da tag, com os `ARG`s de `scripts/agent-pins --print`. Escolha uma versão publicada no npm há pelo menos 1 hora (a data vem no comentário do `--print`).
- A cópia no home não depende disso (se atualiza sozinha); só a reserva e a primeira instalação do home usam essas versões.
- `scripts/pins-check` (#923): os outros pins (binários da imagem, ai-memory, SurrealDB, collector, agent-studio) ao lado da estável. `ADIADO` (em `config/pins-adiados`) é decisão já tomada: só cite. `ATRASADO` é aviso, não bloqueio: liste no relatório e proponha (não exija) um PR de bump. Major novo (DuckDB, SurrealDB, ai-memory) vira issue própria em `arch`.

**Tabela do seletor** (#220, ADR-02): todo id de modelo e esforço de `config/select/models.toml` tem que existir no CLI instalado, senão a sessão abre com outro modelo ou cai na reserva sem ninguém ver. Rode no container `agent` (é onde estão o `claude` e o `codex` instalados), na `main`, com ou sem release:

```bash
scripts/models-check
```

Não chama modelo: lê o binário do `claude`, o `~/.codex/models_cache.json` e os labels do repo. Uma linha por conferência; o código de saída resume:

- **1, linha `FALTA`** (`FALTA <id> (<agente>)`, `FALTA <id> esforço <e> (codex)`, `FALTA linha da fase <fase> (tabela)`, `FALTA label <label> (repo)`): achado que **bloqueia** a release, e também o deploy só de config, até um PR corrigir a tabela ou o CLI ser atualizado (`oute-agents-install`).
- **3, linha `desconhecido`** (cache do Codex ausente ou com mais de 7 dias, binário do `claude` não encontrado, `gh` sem resposta): não foi conferido, e não vale como ok. O aviso em stderr diz a causa; o cache o Codex renova ao abrir. Sem conseguir conferir, vai ao relatório como pendência, para o Bardi decidir.
- **0:** tudo `ok`.

**Issues abertas após merge do PR** (#387): confira quais PRs mergeados desde `LAST` têm issue (citada em `Closes` ou `Refs` no corpo) que continua aberta. Use:

```bash
git log "$LAST"..origin/main --format='%B' | grep -oE '^(Closes|Refs) #[0-9]+' | sort -u | while read line; do
  n="${line#* #}"; echo -n "$n: "; gh issue view "$n" --json state --jq '.state'
done
```

- **Aberta com `## Falta` só de `(ship)`:** é problema (deveria estar fechada); diga qual PR.
- **Aberta com `## Falta` tem critério de build:** esperado (a issue fica aberta até o critério entrar); continue.
- **Fechada:** ok.
- **Erro no `gh`:** pendência, não conferido.

**Alerta de preço aberto** (#340, ADR-08 adendo "Preços"): o agent-studio confere os preços dos modelos todo dia, e um preço errado só aparece no custo estimado depois. Leia os alertas ativos, só `GET`, com a credencial de leitura pelo stdin do `curl` (nunca no argv) e só os tipos e os modelos, sem abrir a tela:

```bash
tok="${AGENT_STUDIO_READ_TOKEN//\\/\\\\}"; tok="${tok//\"/\\\"}"
curl -sS --max-time 30 -K - "$AGENT_STUDIO_URL/v1/alerts" <<<"header = \"Authorization: Bearer $tok\"" \
  | jq -r '.alerts[] | select(.type | IN("price_sources_diverge","price_model_unpriced","price_fixed_differs")) | "\(.type)\t\(.evidence.model // "-")"'
```

- Linha `price_sources_diverge` (fontes divergem), `price_model_unpriced` (modelo em uso sem preço) ou `price_fixed_differs` (preço fixo difere da fonte): **aviso** no relatório, com o modelo; **não bloqueia** a release. Quem decide é o Bardi, olhando a página `/precos` do studio.
- Sem linha: nenhum alerta de preço aberto. `price_changed` (informativo) e `price_source_down` não entram aqui.
- Curl que falha, `AGENT_STUDIO_URL` ou `AGENT_STUDIO_READ_TOKEN` ausente, HTTP diferente de 200: **não conferido**, e não vale como ok. Vai ao relatório como pendência com o motivo (sem o corpo da resposta).

Feito quando: `scripts/agent-pins` saiu 0, ou o que deu `DIFERENTE` está no relatório como bloqueio; `scripts/models-check` saiu 0, ou cada `FALTA` (bloqueio) e cada `desconhecido` (pendência) está no relatório; e cada alerta de preço aberto está no relatório como aviso, ou o relatório diz "preços: não conferido" com o motivo.

## 6b. Fila do canal e rodadas abertas (#650)

Antes de montar qualquer pedido de release, deploy ou verificação ao canal de aprovação, leia o estado:

```bash
oute-inbox          # pedidos pendentes e resultados
oute-swarm busy     # issues com sessão aberta em outra rodada
```

- Pedido pendente de release ou deploy de **outra sessão**: não proponha outro; avise o Bardi (qual pedido, de qual sessão) e espere.
- Pedido de deploy: o `# RESUMO` diz quais rodadas estão abertas e quais sessões caem com o `oute down`/`up`.

Feito quando: a fila e as rodadas abertas estão lidas e anotadas no relatório (passo 7).

## 7. Relatório para o Bardi

Uma mensagem, nesta ordem:

1. **Precisa de release:** sim/não, com os arquivos que decidem.
2. **Versão:** `LAST` → proposta (e o motivo, se não for patch).
3. **CHANGELOG:** ok, ou a lista de achados (fragmento inválido, commit sem entrada, entrada incoerente, fora do lugar), com a correção sugerida. Achado bloqueia a release até virar PR mergeado: diga isso.
4. **Pré-condições:** ok ou o que falhou.
5. **Versões de claude/codex:** as dos `ARG`s, `ok` ou o `DIFERENTE` (bloqueio), e as mais recentes, se estiverem à frente. **Tabela do seletor:** `ok`, cada `FALTA` (bloqueio) ou cada `desconhecido` (pendência, com a causa).
6. **Issues abertas após merge:** PRs mergeados com issue aberta sem motivo escrito (problema a resolver), ou aberta com motivo escrito (normal; diga qual). Nenhuma = ok.
7. **Comandos do Bardi** (no checkout da `main`, no Mac ou no oute-server):
   ```bash
   scripts/release <nova> && git push && git push origin v<nova>
   ```
   Depois do CI `image` da tag terminar (Actions → image), em cada host: `oute update`.
   Sem release: em cada host, `git pull` + `oute down` + `oute up`.
8. **Próximo passo:** depois do deploy, `oute-aidlc-ship-verify` em cada host.

Pare aqui. Não rode os comandos do item 7. O pedido do passo 8 só sai se o Bardi pedir pelo canal.

## 8. Pedido de release pelo canal (só se o Bardi pedir)

Se o Bardi pedir a release pelo canal de aprovação, o pedido leva o sha da `main` conferido no passo 1 (`git rev-parse origin/main`). O script confere esse sha contra o `origin/main` do host antes de qualquer passo e para sem alterar nada se for outro: a release sai da mesma `main` que você conferiu, e não de uma que entrou depois. Monte o pedido com `OUTE_PROPOSE_AGENT=<claude|codex> oute-propose "release <x.y.z>" <<'SH'`, com `<sha conferido>` e `<x.y.z>` trocados pelos valores do relatório, e leia a saída do canal antes de aprovar.

```bash
set -euo pipefail
# RESUMO
# Faz: confere que o origin/main do host é o sha conferido e que scripts/release existe; só então roda scripts/release e publica a main e a tag v<x.y.z>. Para antes de qualquer alteração se faltar algo disso ou se a árvore estiver suja.
# Host: o checkout principal da main no host (oute-server ou Mac). Altera: antes da conferência do sha, só as refs do remoto (git fetch); depois dela, a branch main local (switch e merge --ff-only), VERSION, CHANGELOG.md, o commit de release, a tag v<x.y.z> e o remoto (push da main e da tag).
# Não toca: as worktrees de sessão, os outros branches e os hosts (o deploy é do Bardi, com oute update).
# Reinicia: nada.
SHA_CONFERIDO="<sha conferido>"
VERSAO="<x.y.z>"
[[ -x scripts/release ]] || { echo "scripts/release ausente neste diretório: nada alterado" >&2; exit 1; }
echo "1/4: confere o origin/main com o sha do relatório"
git fetch --quiet --tags origin
atual="$(git rev-parse origin/main)"
[[ "$atual" == "$SHA_CONFERIDO" ]] || { echo "origin/main é $atual, não o conferido ($SHA_CONFERIDO): nada alterado" >&2; exit 1; }
echo "2/4: confere que a árvore está limpa e a main em dia"
git diff --quiet && git diff --cached --quiet || { echo "há alterações locais: nada alterado" >&2; exit 1; }
git switch --quiet main
git merge --quiet --ff-only origin/main
echo "3/4: roda scripts/release $VERSAO na main conferida"
scripts/release "$VERSAO"
echo "4/4: publica a main e a tag"
# CUIDADO: `git push` da main e da tag v$VERSAO publica a release no remoto. Desfazer exige apagar a tag e a release no GitHub; não se desfaz sozinho.
git push origin main
git push origin "v$VERSAO"
```

Feito quando: o pedido sai com o sha do relatório e a saída do canal mostra o passo 1 com o sha igual. Se o passo 1 parar, a release não foi feita: refaça o relatório (passo 1) com a `main` atual.
