### Fixed
- **Relógio do `[prazo]` com chave própria** (#949). O estado do prazo de pergunta usava a chave `ask|`, a mesma dos pedidos do canal de aprovação no `watch`; agora é `perg|`. **Precisa de release** (`docker/oute-swarm` vai na imagem).
