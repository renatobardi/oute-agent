### Added
- **`oute-swarm spawn` avisa quando o `/workspace` está com pouco espaço livre** (#907). O limite é `disk_min_free_mb` em `config/swarm.toml` (2048 MB); abaixo dele o spawn escreve o aviso em stderr e a linha `[disco]` no log da rodada, e abre a sessão mesmo assim. **Precisa de release** (a mudança está em `docker/oute-swarm`, da imagem).

### Changed
- **`oute-swarm close --all --yes` remove as pastas `tmp.*` antigas do `/tmp`** (#907, #900). Só as do próprio usuário, direto no `/tmp`, que não sejam link simbólico e tenham mais de `tmp_max_age_h` horas (`config/swarm.toml`, 24); a contagem sai no terminal e na linha `[tmp]` do log. **Precisa de release.**
