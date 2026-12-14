# Code smells (julgamento) — passo 8 da `oute-aidlc-qa-pr-audit`

Lido sob demanda pelo passo 8 (#961: saiu do corpo da skill para caber no teto de 50000 bytes, #754).

**Code smells (julgamento).** A linha de base abaixo vale mesmo quando o repo não documenta nada, com duas regras: **a regra do repo vence** (se o repo endossa algo que a lista marcaria, suprima o smell) e **smell é sempre julgamento** (`possível <smell>`, nunca violação dura, no máximo SHOULD-FIX). Cada item: o que é → como corrigir. Adaptado e traduzido do code-review de Matt Pocock (MIT), que parte dos smells de Fowler (_Refactoring_, cap. 3):
- **Nome misterioso:** função, variável ou tipo cujo nome não diz o que faz ou guarda. → renomear; se nenhum nome honesto aparece, o desenho está confuso.
- **Código duplicado:** a mesma forma de lógica em mais de um trecho ou arquivo da mudança. → extrair a forma comum e chamar dos dois lados.
- **Inveja de dados:** função que mexe mais nos dados de outro objeto do que nos seus. → levar a função para junto dos dados.
- **Aglomerado de dados:** os mesmos campos ou parâmetros sempre viajando juntos. → juntar num tipo e passar o tipo.
- **Obsessão por primitivos:** string ou número fazendo papel de um conceito do domínio. → dar ao conceito um tipo pequeno próprio.
- **Switches repetidos:** o mesmo `case`/cascata de `if` sobre o mesmo valor em vários pontos. → uma tabela ou polimorfismo compartilhado.
- **Cirurgia com espingarda:** uma mudança lógica espalhada em edições por muitos arquivos. → juntar num módulo o que muda junto.
- **Mudança divergente:** um arquivo editado por vários motivos sem relação. → dividir para que cada módulo mude por um motivo.
- **Generalidade especulativa:** abstração, parâmetro ou gancho para uma necessidade que a spec não tem. → apagar e simplificar até a necessidade aparecer. (Se o não-uso é comprovado por grep, é slop, não smell.)
- **Cadeia de mensagens:** navegação longa `a.b().c().d()` da qual quem chama não deveria depender. → esconder o caminho atrás de uma função no primeiro objeto.
- **Intermediário:** função ou módulo que quase só repassa a chamada. → cortar e chamar o alvo direto.
- **Herança recusada:** implementação que ignora ou sobrescreve quase tudo que herda. → trocar herança por composição.
