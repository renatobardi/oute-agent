### Changed
- **ai-memory 2.5.2 → 3.7.5, servidor e cliente** (#922; decisão do Bardi em 2026-12-13). `ARG AI_MEMORY_VERSION` do Dockerfile e `OUTE_AI_MEMORY_VERSION` do compose juntos. O tarball do cliente agora é conferido com `sha256sum -c` contra o `digest` da release (antes vinha sem checksum). Mudanças de comportamento que valem aqui (ver `docs/upgrading-to-3.0.md` e as notas 3.x do ai-memory):
  - o servidor aplica as migrações V77–V80 na primeira subida (reconstrói `sessions` e `users`; a primeira subida pode demorar mais);
  - `memory_query` passa a buscar também nas observações das sessões por padrão (ranking diferente da 2.x);
  - a sessão retomada depois de uma compactação recebe a âncora pós-compactação em vez de reivindicar um handoff aberto (3.4.0);
  - os comandos de token da 1.x saem (`user add`, `user expire`, `user revive`, `user rotate-token`); o repo não os usa.
  - Flags usadas pelo entrypoint e pelo compose (`install-mcp --session-aware`, `install-hooks --project-strategy repo-root`, `serve --transport http --bind --enable-web`, `backup --to`, `restore --from`, `handoffs --workspace/--expire-all`) conferidas no binário 3.7.5.
  - **Precisa de release** (Dockerfile). Antes do deploy: `oute memory-backup` em cada host.
