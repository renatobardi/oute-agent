### Changed
- **O agent-studio avisa quando o `oute-mini` para de mandar dado** (renatobardi/oute-kit#32). O Mac mini entra em `always_on_hosts` e passa a gerar o alerta "host sem dado" após 30 min, como o `oute-server`. Não precisa de release: entra com `git pull` e o reinício do agent-studio (`config/agent-studio/config.toml`).
