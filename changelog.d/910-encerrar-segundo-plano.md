### Changed
- **Worker encerra o processo em segundo plano** (#910). Antes de `PRONTO` ou `BLOQUEADO`, o worker encerra pelo PID o processo em segundo plano que subiu para o teste (servidor, banco). Não mata por nome nem processo de outra sessão. **Precisa de release** (`docker/swarm-worker.md` entra na imagem, por `docker/Dockerfile:190`).
