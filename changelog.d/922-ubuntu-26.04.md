### Changed
- **Base da imagem: Ubuntu 24.04 → 26.04 LTS** (#922). A 26.04.1 saiu em ago/2026 e é a LTS corrente (suporte padrão de 5 anos). Muda o Python do sistema (venv do agent-studio e `python3-tomlkit` do entrypoint), o OpenSSH e as libs do Firefox ESR. README, `CONTEXT.md` e ADR-01 atualizados. **Precisa de release** (Dockerfile).
