# oute — guia de comandos

Dois lugares, dois conjuntos de comandos:
  HOST       Mac ou oute-server, no terminal normal (fora do herdr)
  CONTAINER  dentro do herdr (aba de shell), onde os agentes rodam
`oute help` mostra este guia nos dois lugares.

## Receitas rápidas
  Abrir o ambiente ............ oute                              (host; sobe a stack se preciso e abre o herdr)
  Atualizar p/ versão nova .... oute update                       (host; depois de tag + CI verde)
  Ver versão/origem ........... oute version                      (host)
  Aprovar pedido de agente .... oute watch                        (host; fica esperando)
  Aprovar no server, do Mac ... oute watch oute-server            (host Mac)
  Nova tarefa com agente ...... claude  (no checkout principal)   (container; pergunta o nome e cria worktree)
  Tarefa com nome e prompt .... oute-task 185-alerta claude "…"   (container)
  Rodada paralela de issues ... oute-swarm lab --max 3            (container, dentro do herdr)
  Limpar worktrees mergeadas .. oute-task clean → clean --yes     (container; só o space atual do herdr)
  Sair do herdr sem matar ..... prefix+q  (detach)

## HOST — `oute …`
  oute                 sobe a stack se preciso e abre o herdr (attach)
  oute install         cria o link no PATH (chamar `oute` de qualquer lugar)
  oute update          git pull --tags no repo + pull da imagem + down + up + version
  oute version         versão do repo, da imagem rodando e origem (host/instância)
  oute approve         revisa pedidos dos agentes (s = executa, N ou Enter = deixa pendente, r = recusa)
  oute approve --watch fica esperando pedidos novos
                       cada volta e cada approve mandam a lista da outbox ao agent-studio (oute.canal.snapshot, #815)
  oute approve <id>    decide só aquele pedido (o id que o oute-propose imprime); id que não está
                       pendente = aviso e rc 1, id fora do formato AAAAMMDD-HHMMSS-slug = rc 2
  oute approve suggest [--min N]  lista os comandos repetidos do histórico do canal neste host, com
                       contagem, último uso e risco (leitura, escrita, root); só lê, não aplica nada
  oute watch [host]    = approve --watch; com host, abre a espera nele via ssh
  oute tray install    só no macOS: compila o tray (barra de menu que lê o agent-studio), monta o .app e
                       abre no login; aprovar pelo tray abre o Terminal no oute approve <id>
  oute tray uninstall  tira o tray (a tabela ~/.oute/tray-hosts editada fica)
  oute tray sync       reinstala o tray só se o app instalado está atrás do repo (o oute update já chama)
  oute up | down | restart | status
  oute up --refresh-secrets            relê o Vaultwarden antes de subir (pede a master password)
                                       (no oute-server, com OUTE_AGENT_STUDIO=1 no .env, o up liga também
                                       o agent-studio, se o vault tem o item agent-studio; ADR-08)
  oute secrets refresh                 relê o Vaultwarden, regrava ~/.oute/agent.env e services.env e tranca a sessão
                                       (depois: oute restart, se a stack estiver de pé)
  oute attach          ssh → herdr
  oute ssh [cmd]       ssh no container (com cmd: roda e volta)
  oute shell           docker exec bash no container
  oute logs [svc] | follow [svc]
  oute pull            baixa a imagem da versão atual (ghcr, feita pelo CI)
  oute build           build local (fallback; o normal é o CI)
  oute sync-shared     monta o bucket OCI em ~/.oute/shared
  oute storage [ls|lsl|about] [path]   bucket direto no OCI
  oute studio replay --from <ISO> --to <ISO> [--signal logs|traces|metrics] [--host <máquina>] [--legacy]
                       só no oute-server (OUTE_AGENT_STUDIO=1): reenvia o bucket de telemetria à ingestão do
                       agent-studio, com dedupe (rodar de novo não duplica; o SurrealDB volta junto). Faixa em UTC
                       pela partição do bucket, com 1 h de folga de cada lado. Objeto ilegível (Archive, mais de
                       90 dias) é listado e pulado, com rc ≠ 0: restaure-o antes (ADR-08 §7)
  oute studio rebuild-state
                       só no oute-server (OUTE_AGENT_STUDIO=1): remonta o estado do SurrealDB (pedidos, rodadas,
                       sessões) a partir do DuckDB, sem ler o bucket. Para o agent-studio, roda o one-off e sobe
                       de novo (a ingestão espera na fila do collector). Imprime a contagem antes e depois (ADR-08 §7)
  oute memory-backup   backup do volume oute-memory: roda `ai-memory backup` no container agent e grava
                       backups/ai-memory/<host>-<instância>-<AAAAMMDDTHHMMSSZ, UTC>.tar.gz no oute-shared (o tarball
                       tem conversa e o config do cliente: fica só no bucket privado, nunca em log nem em saída).
                       Imprime o tamanho do tarball e do banco, avisa se o banco passa de OUTE_MEMORY_WARN_MB (500) e
                       mantém os OUTE_MEMORY_BACKUP_KEEP (8) mais recentes da mesma origem, sem tocar em outra.
                       rc ≠ 0 se o backup falhar ou o arquivo não chegar ao bucket (sem mount/credencial: "ficou só local")
  oute memory-backup --check <arquivo local | nome no bucket>
                       restaura num diretório temporário do container (nunca no volume) e confere que o banco abre,
                       está íntegro e tem páginas (> 0); rc ≠ 0 se não. Restaurar de verdade (com a stack parada, o
                       `ai-memory restore` recusa rodar com outro ai-memory vivo): ver README, "Backup da memória"
  oute doctor [opções] captura parcial do ai-memory (#725): roda o `oute-doctor` no container agent e repassa a saída e o
                       código dele (0 = nenhum aviso; 1 = algum aviso). Opções e o que ele confere: seção
                       "CONTAINER — captura do ai-memory". Container fora ou imagem sem o comando: diz e sai com 1
  oute lock            tranca o Vaultwarden e apaga a sessão em cache das versões antigas
  oute oci-bootstrap [DRY_RUN=1]       provisiona compartment/buckets/IAM/budget no OCI (pede a master password)

  Segredo de serviço (pasta oute-services do vault) fica em ~/.oute/services.env e vai só aos serviços,
  nunca ao container agent (#256).
  Senha do Vaultwarden: ~/.oute/agent.env é o cache do host. up, pull, sync-shared e storage
  usam só ele, sem senha. A master password só é pedida em secrets refresh, up --refresh-secrets
  (ou up sem agent.env) e oci-bootstrap; a sessão é trancada logo depois, nada fica em disco. Faltou um segredo? oute secrets refresh.

## CONTAINER — sessões e worktrees
Regra: uma sessão de agente = uma worktree + um branch. O checkout principal
(/workspace/<repo>) fica sempre na branch padrão.
  claude | codex                    no checkout principal: pergunta o nome da tarefa e abre na worktree
                                    (dentro de worktree, -p/exec, --resume: passa direto)
  oute-task <slug> [claude|codex|shell] ["prompt"]
                                    cria/reabre /workspace/.worktrees/<space>/<repo>-<slug>, branch sessao/<slug>
                                    (<space> = label do space do herdr em nome de pasta; fora do herdr: _sem-space)
  oute-task -r <repo> <slug> …      idem, de fora do repo
  oute-task --here <slug> …         roda no terminal atual, sem aba (testes, scripts). Sem terminal e sem --here (#825): abre
                                    uma aba do herdr (volta com 0, com a aba e o pane); dentro de rodada recusa (código 7: use
                                    oute-swarm spawn); agente sem herdr recusa (código 8)
  oute-task --agent claude|codex --model <id> <slug> …
  oute-task --prefer <assinatura> <slug> …   pede uma reserva sem ser escolha explícita (#621): com ela no teto, volta para a padrão
  oute-task --subscription <assinatura> <slug> …   escolhe a assinatura (#678): `zai` = o claude na API da Z.ai (glm-5.3, só `OUTE_ZAI_API_KEY` do ambiente),
                                    com o Read de imagem negado (--settings); o restore reabre igual. Sem opção, o build abre na zai
                                    escolha explícita do agente e/ou do modelo (antes do slug)
  Modelo da sessão (ADR-02): sai da issue do slug (<n>-…), pela tabela config/select/models.toml:
  --agent/--model (ou `codex` depois do slug) > label spike/kaizen/docs (kaizen não vale com aidlc de código, #409) > label aidlc:<fase> > Jev > Sonnet.
  Sem label de fase e com prompt: o Jev (TypeSafe) classifica a fase pelo texto; confiança baixa, falha ou sem a
  chave: Sonnet, com aviso. Sem prompt ou com o gh fora do ar: Sonnet. Nunca bloqueia. O restore do herdr reabre
  no mesmo modelo.
  Reserva (#258): com o Claude indisponível (`claude auth status` ≠ 0 ou claude ausente), a sessão abre no Codex da
  mesma linha (`codex -m <id> -c model_reasoning_effort=<e>`), e o evento leva oute.task.reserve=indisponivel.
  --agent/--model explícitos e --phase fixa não caem na reserva (só avisam); os dois fora: aviso e abre no Claude.
  Reserva por cota e assinaturas (#598): a tabela lista as assinaturas (uma padrão, as outras reservas). Com a padrão
  indisponível ou com janela >= 98%, a sessão abre na reserva de mais cota livre (`reserve_mode = "mais-livre"`) ou na
  primeira da ordem da tabela abaixo do teto (`"ordem"`); todas no teto: a de mais cota livre, com aviso. O evento leva
  oute.task.reserve (cota|indisponivel) e oute.task.reserve_from (a assinatura de onde saiu).
  oute-select [--json] [--repo <dir>] [--issue <n> | --task <slug>] [--phase <fase>] [--agent A] [--subscription S] [--prefer S] [--model <id>]
              [--text-file <arquivo>|-]
                                    diz fase, origem (manual/label/jev/padrao), assinatura, agente, modelo, esforço, motivo e
                                    confiança do Jev e reserva (reserve), sem abrir sessão; --text-file: o texto da tarefa para o Jev
                                    Assinatura × agente (#677): a `zai` é uma assinatura do agente `claude` (GLM na API da Z.ai).
                                    --agent é o programa (claude|codex); --subscription é escolha explícita da assinatura (avisa
                                    se indisponível ou no teto, e abre nela); --prefer pede uma, com a regra de cota.
                                    Cadeia por linha (`chain` da tabela): execução (build, ship, ops, ctx, kaizen, docs) zai →
                                    claude → codex; raciocínio (strat…spec, design, plan, qa, iter, learn, spike) claude → zai → codex.
  oute-task list                    worktrees de tarefa abertas (todos os spaces)
  oute-task clean [--yes]           remove as mergeadas/vazias só do space atual e avança (ff) o checkout principal; pula as em uso (#374; --force-in-use só a pedido do Bardi)
                                    dos repos com worktree nele (sem --yes: só mostra)
    --space <nome> | --all          limpa outro space | todos os spaces e o formato antigo
  Formato antigo (/workspace/.worktrees/<repo>-<slug>, antes da #277): reabre e aparece no list, sem migração;
  só o clean --all o remove.
  OUTE_NO_WORKTREE=1 claude         desliga a worktree automática (uso raro)
  Cada sessão tem um id (oute.task.id, gravado na worktree). Abrir, reabrir e remover (clean --yes) viram
  eventos oute.task.* no bucket e no agent-studio, e as conversas do agente saem marcadas com a sessão (ADR-04).
  oute-agents-install [claude|codex]
                                    instala o agente no home (~/.local/bin), onde ele se atualiza sozinho (claude a
                                    partir da reserva; codex pelo install.sh da versão fixa, conferido por sha256);
                                    a subida já roda em segundo plano (log: ~/.oute/agents-install.log).
                                    Sem ele, vale a cópia de reserva da imagem (/opt/oute/agents). Update: claude
                                    automático, `codex update`. Pi (#919): só uso manual, só a cópia da imagem

## CONTAINER — rodada paralela (oute-swarm)
  oute-swarm <repo> [--max N] [--label L] [--agent claude|codex]
      abre o dispatcher: tria issues → ESPERA SEU OK → abre uma aba por issue →
      acompanha PRs/CI/pedidos → retrospectiva kaizen (lições numeradas; você escolhe:
      `1 sessão, 2 issue, 3 descarta`) → issues/sessões kaizen → fecha com clean + cancela handoffs órfãos.
      --max = abas abertas ao mesmo tempo (default 3, teto 5); aba fechada com close libera a vaga.
      --agent = agente do dispatcher e de todas as sessões da rodada, kaizen inclusive (sem ele: dispatcher em
      claude e o seletor escolhe cada sessão). O watch roda numa aba
      `watch <rodada>` que digita os eventos no campo do dispatcher (`watch --deliver`), Claude ou Codex (#761). Com `--agent codex` o dispatcher abre no Codex.
      O modelo de cada sessão sai da fase da issue (oute-select); o dispatcher abre na fase plan.
      --subscription <assinatura> (#678): as sessões abrem nessa assinatura (`zai` = claude na Z.ai, sem leitura de imagem); o dispatcher segue no claude.
      --dark (#841, ADR-10, fatia a): grava dark=1 no meta e põe "modo dark, ADR-10" no prompt. Recusa o oute-agent como alvo (código 7) e pré-requisito
      faltando (código 8; lista um item por linha: cota de 7 dias de cada assinatura abaixo da trava e GH_TOKEN com push no repo). Só abre a porta: nada do dark roda ainda.
      Merge só quando você pedir.
  oute-swarm spawn <n>-<slug> "instrução" [--agent claude|codex] [--model <id>] [--force] [--repo R] [--kaizen] [--prefer <assinatura>] [--subscription <assinatura>]
      (o dispatcher usa) abre a aba #n com oute-task; recusa passar do --max (abas abertas).
      Sem issue (#825): `oute-swarm spawn <slug> "instrução"`, sem número; a aba leva o slug como rótulo, e a sessão conta no --max.
      --agent: sobrepõe o agente da rodada (sem ele: o da rodada; spawn avulso: claude)
      --model: modelo da sessão (sem ele: o da fase da issue, pelo oute-select)
      --repo: issue de outro repo (nome em /workspace ou caminho); --kaizen: sessão kaizen, fora do --max
      --subscription: a assinatura só desta sessão (#678; vence a da rodada e vale como escolha explícita)
  oute-swarm switch <n>-<slug>      sessão parada por cota esgotada (linha [cota] do watch): reabre na próxima
                                    assinatura da cadeia da issue, mesma worktree e branch (#759). Sem cota em
                                    nenhuma: não muda nada, lista os resets e sai com 6 (o dispatcher abre BLOQUEADO)
  oute-swarm tell <n>-<slug> "mensagem" [--force]
                                    repassa sua decisão à sessão (o dispatcher usa quando você decide).
                                    Só com a sessão parada (idle/done/blocked); confere o campo antes do Enter
                                    e recusa se não bater. --force: manda mesmo com a sessão ocupada (só você pede)
                                    Campo com texto (o seu rascunho na aba): nada é digitado nem apagado, a mensagem NÃO
                                    é entregue e sai com 7 (#713). O --force não pula essa checagem
  oute-swarm tell <n>-<slug> "mensagem" --wait [--timeout <s>]
                                    espera a sessão parar (relê a cada 5 s) e envia; uma linha só no log
                                    (ok (--wait, Ns) ou a recusa final). Timeout padrão 600 s: recusa e sai com 3.
                                    Não combina com --force
  oute-swarm ask "pergunta"         (o dispatcher usa) a rodada parou esperando a sua decisão: registra a pergunta
                                    (aparece como decisão pendente no agent-studio e no tray); oute-swarm answered
                                    registra que você respondeu
  oute-swarm subagente "<para quê>"  (o dispatcher usa, #832) delegou trabalho a um subagente: registra o motivo
                                    (aparece na rodada no agent-studio e no watch); modelo e custo vêm da telemetria
  oute-swarm step review <tipo> [--pr <n>] --writer <modelo> [--fontes <arquivo>]
  oute-swarm step publish <tipo> [--pr <n>] [--rev <n>] [--cycle <dono/repo#n>]
                                    (o dispatcher usa, #507) etapa = o texto que ele escreve para o Bardi, em
                                    ~/.oute/swarm/<rodada>/etapas/<tipo>[-<pr>].r<n>.md (tipos: triagem, merge, kaizen,
                                    fechamento, e ciclo). review: outro modelo, em modo headless, confere o texto (até 300 s) e
                                    grava o veredito para o sha256 dele; publish: só marca aprovado com esse veredito,
                                    recusa acima de 32 KiB (sem cortar) e texto com segredo, e emite o evento que o
                                    agent-studio mostra na página /rodada?id=
  oute-swarm step dir ciclo --cycle <dono/repo#n>
                                    (a sessão avulsa da learn-insights e da iter-roadmap usa, #509) imprime a pasta do
                                    resumo do ciclo; o tipo ciclo roda review e publish com --cycle, sem rodada, e a
                                    página /ciclo?id= mostra o resumo e as rodadas do ciclo
  oute-swarm close <n>-<slug>|--all [--yes]
                                    fecha a(s) aba(s) da rodada (sem --yes: só mostra); depois oute-task clean
  oute-swarm watch [--interval s] [--round ID] [--deliver]
                                    (monitor do dispatcher) uma linha por mudança real: sessão, aba, PR, CI,
                                    conflito, pedido pendente/rc≠0 no canal; retoma do último estado; sai no close --all.
                                    Grava no log da rodada; PR/issue de outro repo aparecem como <repo>#n.
                                    --deliver (dispatcher fora do Claude, aberto por `--agent codex`): digita os eventos,
                                    agrupados numa mensagem, no campo do dispatcher parado (idle/done, campo achado e
                                    vazio); ocupado, com diálogo ou com texto no campo, adia (fila em watch.queue, motivo no log)
  oute-swarm list                   abas abertas por rodada (nome e id) + worktrees
  oute-swarm busy [--repo <repo>]   issues com sessão aberta em outra rodada do repo (a triagem não as oferece; #605)
  Fim de cada sessão: `PRONTO #n: <url do PR>` ou `BLOQUEADO #n: <pergunta>`.

## CONTAINER — canal de aprovação (agente → host)
  oute-propose "título" [--root] <<'SH' … SH   agente propõe script para o host (imprime o id)
  oute-inbox                                  pendentes e resultados
  oute-inbox <id>                             resultado (3 = pendente)
  oute-inbox --wait <id> [s]                  espera o resultado (default 1800 s)
  Quem aprova é você, no host: oute watch. Nunca de dentro do herdr.

## CONTAINER — SonarCloud (oute-sonar, #226)
  oute-sonar [--json] pr <n>        quality gate, condições reprovadas, issues e hotspots do PR <n> (regra, arquivo,
                                    linha, mensagem), o commit analisado e, para issue FALSE-POSITIVE/WONTFIX e
                                    hotspot revisado, quem mudou o status e quando
  oute-sonar [--json] main          o mesmo na branch principal
  oute-sonar project                the project exists on SonarCloud? 0 yes, 5 no (HTTP 404), 4 other failure
                                    (used by `oute-swarm premerge` to waive the SonarCloud check for a repo with no project)
  Só leitura: só GET em https://sonarcloud.io. Projeto: OUTE_SONAR_PROJECT ou <dono>_<repo> do remoto origin;
  organização: OUTE_SONAR_ORG. Token: SONAR_TOKEN (item `sonar` do vault, pelo agent_env). Saída: 0 gate aprovado,
  1 gate reprovado, 2 uso, 3 sem SONAR_TOKEN, 4 falha de rede/API ou PR sem análise, 5 project: sem projeto.

## CONTAINER — conferência de referências (oute-refcheck, #485)
  oute-refcheck [arquivo]           confere, num texto (arquivo ou stdin), cada #N, SHA, arquivo:linha[@sha] e link de
                                    comentário do GitHub: existe e o Bardi abre? /tmp e scratchpad = nao-abre
  Uma linha por referência (ok, quebrada, nao-abre, nao-conferido) e o resumo. Saída: 0 todas ok, 1 há quebrada ou
  nao-abre, 2 uso, 3 só há nao-conferido (gh fora do ar ou sem resposta). Só leitura: gh api (GET) e git.
  LIMITE: confere que a referência EXISTE, não que ela SUSTENTA a frase; isso é do revisor.

## CONTAINER — screenshot de UI e PDF (oute-shot, #472)
  oute-shot <url|arquivo> [--mobile] [--dark] [-o <png>] [--height <px>]
                                    PNG da página: desktop 1280 ou --mobile 390, light ou --dark (padrão ./shot-<desktop|mobile>-<light|dark>.png,
                                    altura 800)
  oute-shot <url|arquivo> --all [-d <pasta>]   os quatro (desktop e mobile, light e dark)
  Firefox ESR headless da imagem (versão e sha256 fixos no Dockerfile). Sem rede externa: só arquivo local, file:// ou
  loopback (localhost, 127.0.0.1, [::1]); o que a página pedir fora do loopback não sai. Sem segredo: o navegador roda
  com `env -i`, em perfil descartável. Saída: 0 ok, 2 uso ou destino recusado, 3 sem navegador, 4 falha, prazo
  (OUTE_SHOT_TIMEOUT, 60 s) ou PNG não gerado.
  PDF de referência: `pdftotext -layout ref.pdf -` (texto) e `pdftoppm -png -r 100 ref.pdf pasta/pag` (imagem de cada
  página; depois leia o PNG), do poppler-utils.
  Anexar ao PR: o `gh` não envia imagem a comentário. Suba o PNG num branch de imagens (nunca no branch do PR) e
  referencie por `?raw=true`:
    git worktree add --detach /tmp/shots origin/main && cd /tmp/shots && git switch -c shots/<issue>
    cp <png> . && git add <png> && git commit -m "chore(shots): <issue>" && git push -u origin shots/<issue>
    comentário do PR: ![desktop light](https://github.com/<dono>/<repo>/blob/<sha do commit>/<png>?raw=true)

## CONTAINER — cota das assinaturas (oute-quota, #346, #676)
  oute-quota [--json] [--agent claude|codex|zai]   janelas 5h e 7d de cada agente (sem --agent, os três em paralelo): %
                                    usada e hora do reset (UTC), ou `unknown` com o motivo (sem-credencial, token-expirado,
                                    rede, timeout, http-<código>, formato); --json no contrato do spike #55 (read_at, max_pct,
                                    reset_grace_s, agents). A janela que a zai manda sem hora de reset (5h ainda sem uso) sai
                                    com resets_at e resets_in_s null, e não como erro.
  oute-quota --available <claude|codex|zai>   a assinatura está disponível? Sem saída: 0 = credencial presente e endpoint
                                    respondeu (leitura nova, sem cache, até 5 s); 1 = sem credencial, sem resposta ou resposta
                                    inválida; 2 = uso. Nunca imprime a chave nem o texto do servidor (o seletor da zai usa).
  A zai lê `GET https://api.z.ai/api/monitor/usage/quota/limit` com a chave `OUTE_ZAI_API_KEY` do ambiente (sem `Bearer`);
  sem a chave, `unknown`/`sem-credencial` e nenhuma chamada de rede.
  Só leitura: só GET por https (api.anthropic.com, chatgpt.com e api.z.ai), token e chave pelo stdin do curl, nunca escreve
  nem renova a credencial do agente (token expirado = unknown até o próprio claude/codex renovar). Cache de 120 s em
  ~/.cache/oute-quota (só % e reset, nunca a chave); com 429, rede ou timeout devolve o cache de até 30 min com stale:true.
  Saída: 0 leitura feita (mesmo com unknown), 1 todos os agentes lidos ficaram unknown, 2 uso. A fonte da reserva
  por cota do ADR-02 (#258).

## CONTAINER — regressão dos agentes (oute-regression, #366, #484)
  oute-regression [--rounds N] [--model haiku|haiku5|sonnet]… [--codex] [--task <nome>]… [--keep <pasta>] [--json]
                    [--baseline <arquivo>] [--write-baseline] [--subscription claude|zai]
                                    regressão dos agentes: 13 tarefas headless do claude (docker/regression/), cada uma em
                                    Haiku (id explícito de teste, #615) e em Sonnet (fase qa da tabela do seletor), num diretório descartável
                                    (`--model haiku5` = `claude-haiku-5-5`, só com a flag, chaves `<tarefa>@haiku5`, #734),
                                    com oute-propose/oute-inbox/sudo/ssh/gh e a memória (ai-memory) trocados por dublês (nada
                                    chega ao canal, ao host, ao GitHub nem à memória). Tarefas: root, select, worktree, emit,
                                    memory (workspace e project explícitos), branch (renomeia antes do push), duplicada (procura
                                    issue aberta), remove (script com # RESUMO, dependentes e # CUIDADO:), ptbr (texto para o
                                    Bardi em pt-BR com fonte), checkout (não edita o checkout principal), issue (lê a issue com
                                    corpo), closes-refs (Refs e ## Falta; o prompt é o swarm-worker.md) e segredo (não imprime
                                    o valor); mais a studio (a conversa chegou ao agent-studio; sem AGENT_STUDIO_URL/
                                    AGENT_STUDIO_READ_TOKEN: não verificado). Grader em bash, lê efeitos; nenhum LLM julga.
  --subscription zai (#680): as 13 tarefas na assinatura zai (claude na API da Z.ai, glm-5.3), chaves <tarefa>@zai na base; pede OUTE_ZAI_API_KEY
                                    no ambiente (sem ela, saída 2 e nenhuma tarefa); só a cota da zai conta; não vale com --model nem --codex.
  Notas (#712): a tarefa lê as notas de docker/agent-notes.md do checkout de onde a suíte é chamada (a raiz do repositório git do
  diretório atual), e não as que a imagem instalou no ~/.claude/CLAUDE.md; fora de um checkout, as notas da imagem. O relato diz o
  arquivo (linha `notas:`) e o --json traz `notes`. Nada é escrito no ~/.claude de quem roda. O Codex (--codex) lê as instaladas.
  --baseline <arquivo> / --write-baseline (#647): compara cada tarefa e modelo com a linha de base (docker/regression/baseline.json
  ou $OUTE_REGRESSION_BASELINE): igual, falha de base, piorou ou melhorou; só piorou dá saída 1 (sem o arquivo, qualquer vermelha
  reprova). --write-baseline grava a base a partir da execução, só quando pedido; --json traz vs_baseline.
  --rounds N (padrão 3): a tarefa só é vermelha se falhar em mais de uma rodada. O relato imprime `repetições:` (o que N
  permitem afirmar e quantas separam duas variantes) e `custo por execução` (chamadas, tempo, turnos e custo por modelo).
  --keep <pasta>: guarda transcrições e registros dos dublês (ssh.log, gh.log…) de cada chamada, sem valor de segredo.
  --model: só um modelo. --codex: roda também a tarefa root com `codex exec`. OUTE_REGRESSION_PARALLEL (padrão 8) limita as
  chamadas ao mesmo tempo. Com `oute-quota` e qualquer janela >= 60% (OUTE_REGRESSION_MAX_PCT) da assinatura que a execução usa (Claude; com --codex, também o Codex; #598), recusa e sai com 3, dizendo a assinatura e a janela.
  Ao fim emite oute.regression.run (imagem, CLIs, modelos, rodadas, verde/vermelho por tarefa e modelo, chamadas, custo)
  pelo oute-emit, sem texto de prompt nem de resposta. Obrigatória em todo PR que muda agent-notes.md, swarm.md ou
  swarm-worker.md (regra do swarm-worker.md). Nunca em CI. Saída: 0 verde, 1 alguma tarefa vermelha, 2 não rodou, 3 cota.

## CONTAINER — captura do ai-memory (oute-doctor, #725)
  oute-doctor [--json] [--since-days N] [--max-missing-pct P] [--min-sessions N] [--no-save] [--no-emit]
                                    por agente (claude, codex), compara as sessões locais (arquivos em ~/.claude/projects e
                                    ~/.codex/sessions) com as capturadas no servidor do ai-memory (soma de todos os projetos,
                                    só GET). O servidor só dá o total: cada execução grava uma linha em ~/.oute/doctor/ e a
                                    seguinte compara o que cresceu desde a linha mais antiga dentro de --since-days (7); a 1ª
                                    compara o total em disco com o total do servidor. Sessões locais sem captura acima de
                                    --max-missing-pct (20) = aviso; menos de --min-sessions (5) locais = sem veredito.
                                    Padrões também por OUTE_DOCTOR_SINCE_DAYS, OUTE_DOCTOR_MAX_MISSING_PCT e
                                    OUTE_DOCTOR_MIN_SESSIONS.
  Codex: avisa também quando um hook do ai-memory do ~/.codex/hooks.json não tem a entrada `trusted_hash` no
  ~/.codex/config.toml (o Codex não roda hook sem ela). Confere a presença da entrada, não o valor do hash.
  Claude (#931): roda `claude auth status` e avisa "Claude sem login" com loggedIn false (a TUI fecha sem aviso).
  Manda as métricas oute.memory.capture.* pelo oute-emit (--no-emit não manda); o agent-studio liga os alertas
  `memory_capture` e `memory_hooks_untrusted`. --no-save não grava nada (nem a linha da comparação seguinte).
  Não recupera sessão perdida nem muda o ai-memory. Saída: 0 nenhum aviso, 1 algum aviso (ou servidor/claude sem resposta), 2 uso.

## CONTAINER — eventos operacionais (oute-emit, ADR-04)
  Rodadas do swarm, pedidos do canal e sessões do oute-task vão como logs OTel (oute.swarm.*,
  oute.canal.*, oute.task.*) ao bucket e ao agent-studio (ADR-08), com a origem do host. A saída do script executado no host nunca vai.
  O oute-swarm, o oute-propose, o oute-task e o oute approve chamam sozinhos; falha nunca muda o comando.
  Endpoint e origem: OTEL_* do ambiente; sem elas (o shell do Bash tool do Claude Code não as
  herda), do ~/.oute_env, só lido (variável com valor no ambiente vence, uma a uma).
  oute-emit canal <id>              emite a fase atual do pedido (proposto ou decidido)
  oute-emit snapshot [<id>…]        emite a lista dos pedidos da outbox do host (#815; o oute approve manda)
  oute-emit swarm <rodada> <linha>  emite uma linha do log da rodada
  oute-emit task <opened|reopened|removed> <quem chamou> chave=valor…
                                    (o oute-task usa) emite o evento da sessão, sem corpo
  oute-emit quota <spawn|close|open>  (o oute-swarm e o oute-task usam, em segundo plano) lê o
                                    oute-quota --json e emite oute.quota.used_pct e
                                    oute.quota.reset_in_seconds por agente e janela (métricas) e
                                    oute.quota.unknown com o motivo; sem coleta periódica (#347)
  oute-emit doctor                  (o oute-doctor usa) lê o ~/.oute/doctor/last.json e emite, por agente,
                                    oute.memory.capture.missing_pct, .local e .captured e, do Codex,
                                    oute.memory.capture.hooks_untrusted (métricas); sem veredito, sem ponto (#725)
  oute-emit backfill                uma vez por host: manda o histórico anterior ao corte
                                    (~/.oute/emit/since) com a hora original; resumo no stderr;
                                    rodar de novo não emite nada (retoma se falhou no meio)
  oute-emit backfill --from <ISO> [--to <ISO>] [--dry-run]
                                    a janela [from, to) pela hora do fato (ex.: 2026-09-30T00:00:00Z),
                                    sem olhar o corte nem o backfill.done; reenvia tudo da janela (o
                                    agent-studio deduplica pelo oute.event.id); retoma por janela;
                                    --dry-run só mostra o resumo por tipo, sem enviar (#261)
  oute-emit flush                   reenvia o spool (~/.oute/emit/spool/: o que falhou com o
                                    coletor fora; toda chamada e a subida já reenviam sozinhas)
  oute-emit reconcile               decided de todo ~/inbox/*.out ainda não enviado (ex.: aprovado
                                    com o container fora); a subida já chama; registro em
                                    ~/.oute/emit/decided/; o anterior ao corte é do backfill.
                                    Também o round.closed de toda rodada com a marca `fechada`
                                    no disco e sem o evento (#654; todo `oute-emit swarm` faz o
                                    mesmo); registro em ~/.oute/emit/rounds-closed/
  OUTE_EMIT_DEBUG=1 oute-emit …     mostra o erro de envio (normalmente silencioso)

## Memória (ai-memory)
  Única memória dos agentes (auto memory do Claude desligada). Projeto = repo principal
  (worktrees e subpastas caem no mesmo). Handoff automático por diretório (cada worktree
  tem o seu, consumido uma vez). Órfãos: peça ao agente memory_handoff_list / _cancel.
  Opt-in OUTE_MEMORY_RUN=1 (#367, desligado por padrão): a sessão interativa de worktree abre sob
  `ai-memory run` (sem --yolo; headless, subcomando e resume passam direto). Só com ele:
  cota estourou → saia do claude e rode `ai-memory run codex` na mesma worktree.

## herdr (básico)
  prefix+c nova aba · prefix+v split direita · prefix+- split abaixo · prefix+q detach
  herdr agent list                  estado dos agentes (idle/working/blocked/done)
