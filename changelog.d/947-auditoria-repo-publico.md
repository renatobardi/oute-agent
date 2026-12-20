### Changed
- **Auditoria de PR em repositório público não detalha como explorar a falha** (#947). A skill `oute-aidlc-qa-pr-audit` (passo 12) manda o comentário dizer onde está a falha e o que corrigir, e levar o detalhe explorável à sessão autora por arquivo privado. Não muda a escala de severidade nem o gate de merge. **Não precisa de release** (a skill entra com `git pull`).
