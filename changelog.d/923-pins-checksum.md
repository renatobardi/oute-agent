### Security
- **Build reprodutível: binários de terceiros com versão e sha256 fixos** (#923). herdr 0.9.5, rclone 1.76.1, gh 2.107.0 e uv 0.13.15 deixam o `curl | sh` (e o apt sem versão, no gh) e passam a baixar o artefato versionado da release no GitHub, conferido com `sha256sum -c` contra o `digest` publicado (`ARG <NOME>_VERSION` + `<NOME>_SHA256_ARM64/AMD64`). aws cli e gcloud baixam o arquivo versionado com sha256 fixo (os dois não publicam sha256). oci-cli fixo em 3.98.0 no pipx. **Precisa de release** (Dockerfile).

### Added
- **`scripts/pins-check`** (#923): lista cada versão fixa do repo ao lado da estável no npm, PyPI e GitHub; sai 1 com pin atrasado e 2 com fonte que falhou ou pin ausente. Roda no bash 3.2 do Mac. Item novo do passo 6 da `oute-aidlc-ship-release`. Teste `tests/pins-check.test.sh`, sem rede.
