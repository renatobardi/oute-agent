### Changed
- **swarm: menos perguntas** (#939, alavanca B).
  - **Merge autorizado no ok da triagem:** a autorização permanente de merge da rodada vem ligada por padrão, com as condições de sempre (auditoria `merge como está`, CI verde, head auditado), e o Bardi a desliga com uma opção. Não vem ligada quando o merge na `main` publica sozinho.
  - **Worker decide dúvida pequena:** o que não muda o critério de aceite e é reversível, ele decide pela leitura conservadora, registra em `## Decisões` no corpo do PR e segue. `BLOQUEADO` fica para critério de aceite, ação irreversível ou o que só o Bardi sabe.
  - **Sessão em modelo diferente:** aberta num modelo diferente do da triagem, ela gera só um aviso; desfaz a pergunta da #934.
  - ADR-07 com adendo. **Precisa de release** (prompts na imagem).
