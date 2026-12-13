### Changed
- **Acompanhamento do swarm: sem projeto no SonarCloud, o CI verde não exige o check** (#909). Repo com `oute-sonar project` = 5 não tem o `SonarCloud Code Analysis`; o dispatcher passa a ler o CI verde sem ele, também no item do #426. **Precisa de release** (`docker/swarm/acompanhamento.md` entra na imagem, em `/usr/local/lib/oute/swarm/`, por `docker/Dockerfile:191`).
