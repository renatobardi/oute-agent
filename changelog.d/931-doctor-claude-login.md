### Added
- **`oute-doctor` avisa "Claude sem login"** (#931). Roda `claude auth status` (só leitura) e, com `loggedIn: false`, dá aviso (rc 1) dizendo para rodar `claude auth login`: sem login a TUI do Claude fecha sem mensagem. Sem resposta no prazo ou saída sem `loggedIn`: `indeterminado`. Nada da conta entra no relatório. **Precisa de release** (o `oute-doctor` vai na imagem).
