### Fixed
- **Servidor de teste órfão não segura mais a vaga de teste** (#999). O `tests/lib/otlp-receiver.py` fecha os descritores herdados (a vaga do `tests/lib/slot.sh`) e encerra sozinho quando o teste que o subiu morre. Quando o `slot_take` espera mais de 60 s (`OUTE_TEST_SLOT_WARN`), o aviso traz o pid e o comando de quem segura cada vaga. Número de vagas e prazo de espera não mudam.
