### Changed
- **swarm: vigia ativa sem modelo** (#939, alavanca A). O `oute-swarm watch` cobra as sessões sozinho:
  - **Pendência parada:** sai aos 10 min (antes 30) e repete a cada 30 min (antes 2 h). Fila de entrega ao dispatcher parada vira aviso em 10 min (antes 1 h).
  - **Cobrança automática:** sessão `idle`/`done` sem PR, ou com o PR em CI vermelho, recebe do próprio `watch` um `tell` com o que fazer (abrir o PR ou `BLOQUEADO`; corrigir o CI), uma vez por episódio, com o prefixo `[watch <rodada>]`. A linha `[cobranca]` vai ao log e ao dispatcher.
  - **Quando não cobra:** sessão `blocked` ou `working`, ou item com pergunta ao Bardi sem resposta.
  - `OUTE_WATCH_NUDGE=0` desliga a cobrança; os prazos seguem ajustáveis por `OUTE_WATCH_STALL_S`, `OUTE_WATCH_PEND_REPEAT_S` e `OUTE_WATCH_DLV_STALL_S`.
  - **Precisa de release** (o `oute-swarm` e o `swarm/acompanhamento.md` vão na imagem).
