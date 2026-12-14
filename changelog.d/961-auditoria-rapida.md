### Changed
- **Auditoria mais curta** (#961). A `oute-aidlc-qa-pr-audit` não roda de novo o gate que o CI do head já passou, usa Go e Postgres da imagem e os caches do home (Go, npm, Playwright) no `env -i`, abre navegador só para achado concreto ou comportamento visual sem captura (sem subir a base para comparar) e reaudita só o delta. A lista de code smells foi para `smells.md`, lida sob demanda. Nas rodadas de 14/12, a auditoria de PR de interface levava 17 a 32 min, quase tudo instalando ferramentas e refazendo a verificação visual.

### Added
- **Go e Postgres na imagem** (#961): `golang-go` com `GOTOOLCHAIN=auto` no `go.env` (a versão do `go.mod` vem do proxy do Go, conferida pelo sumdb, para o `~/go` do volume) e os binários do Postgres (`initdb`, `pg_ctl`, `postgres`) no PATH, sem serviço. **Precisa de release** (`docker/Dockerfile`, a skill e o `swarm-worker.md` vão na imagem).
