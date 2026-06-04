# Done Gate — `status: done` é transição verificada, não manual

> Uma feature/story não vira `done` porque o agente acha que terminou. Vira
> `done` porque uma verificação objetiva passou. O agente é o *worker*; o
> gate é o *checker*. Separar os dois é o que impede "declarar vitória cedo".

## 1. Problema — gate manual confia no julgamento do agente

No fluxo anterior, o passo final da story era: o agente edita
`status: done` no frontmatter e roda `progress.sh`. O `done` dependia da
confiança do agente — e agentes são sistematicamente superconfiantes
(papel cheio ≠ respostas certas). O Gate 2 (review humano do diff) mitiga,
mas o *registro de estado* ainda era um `sed` que qualquer sessão podia
aplicar sem prova.

A lição de "feature list é primitivo do harness": **o agente não muda o
estado da feature; a verificação muda.** A única transição para `done` é
um comando de verificação que passou.

## 2. Solução — `close-story.sh` é a única porta para `done`

[`scripts/close-story.sh`](../scripts/close-story.sh) é o gate. Ele:

1. Confere que o **Evidence Bundle** existe — `docs/memory/execution/<data>-<id>.md`
   (o Final Artifact, [`06b-final-artifact-template.md`](06b-final-artifact-template.md)).
   Sem evidência registrada, não fecha.
2. Roda os gates objetivos, na ordem: `pnpm typecheck` → `pnpm lint` →
   `pnpm test:unit` (cai para `pnpm test` se `test:unit` não existir).
3. Roda `validate.sh` (convenções + runnabilidade + integridade).
4. **Só se tudo verde**: aplica `status: done`, atualiza `updated`,
   recalcula `progress.sh <sprint>` e emite `story_closed` na telemetria.
5. Se **qualquer** gate falha: emite `gate_failed`, **não** toca o
   frontmatter, sai 1. A story continua no estado anterior.

Resultado: `done` passa a ser um fato verificável, não uma asserção. O
`sed` manual sai do fluxo feliz.

## 3. Reforço em CI — `validate.sh` check #13

Mesmo que alguém edite `status: done` à mão (fora do `close-story.sh`),
`validate.sh` falha se a story `done` não tiver
`docs/memory/execution/<data>-<id>.md`. O gate é imposto duas vezes: em
runtime (close-story.sh recusa) e em CI (validate.sh falha). Pass-state
gating não tem porta dos fundos.

## 4. Como entra no fluxo da story (`SKILL.md` §D)

O passo 10 de §D deixa de ser "setar `status: done` + rodar progress.sh" e
passa a ser:

```bash
bash <skill>/references/scripts/close-story.sh <sprint-N> <story-id>
```

O script faz o resto (gates → done → progress → telemetria). Se ele recusa,
o trabalho **não está pronto** — leia o gate que falhou, corrija, rode de
novo. "Rodou de novo até passar" aqui é o comportamento desejado: o loop
tem estado terminal objetivo (gates verdes), não um teto de tentativas.

O mesmo vale para bugs (§E passo 7).

## 5. Relação com os gates humanos

| Gate | O que verifica | Quem decide |
|------|----------------|-------------|
| Gate 1 (Plan Artifact) | intenção: escopo, arquivos, riscos | humano |
| Gate 2 (review do diff) | qualidade: o código está bom? | humano |
| **Done Gate (close-story.sh)** | correção: gates objetivos passam? | **máquina** |

O Done Gate não substitui o Gate 2 — roda **depois** da aprovação do diff.
Ele garante que o *registro* de `done` carrega prova objetiva, fechando a
lacuna entre "humano aprovou o diff" e "o estado persistido diz done".

## 6. Anti-padrões

- ❌ Editar `status: done` no frontmatter à mão (CI #13 pega).
- ❌ Marcar `done` com Evidence Bundle vazio ou sem §4.3 (Regiões NÃO
  testadas).
- ❌ "Refatorar de quebra" depois do verde — altera a fronteira do que foi
  verificado. Abra outra story.
- ❌ Tratar gate vermelho como teto de tentativas ("tentei 3x, deixa
  assim"). Gate vermelho = não pronto.
