---
stage: <stage-id>                # slug estável; nunca renomeie sem migrar Z e graph.json
order: <NN>                      # posição no modelo de execução (usado no índice L1)
status: active                   # active | archived
last_touched_story: <story-id>
last_touched_at: <YYYY-MM-DD>
reads_state:                     # ids do State Register (Z) — ver 17-state-register-protocol.md
  - <state-id>
writes_state:
  - <state-id>
---

# Stage: <stage-id>

> Nível **L2** do Behavior Map. Protocolo:
> [`references/05-execution/16-behavior-map-protocol.md`](../../../references/05-execution/16-behavior-map-protocol.md).

## 1. Propósito

<Uma frase. O que este stage faz no fluxo de execução. Não descreva
arquivos — descreva comportamento observável.>

## 2. Gatilho e saída

| | |
|---|---|
| **Entra quando** | <condição de entrada: request HTTP, submit de form, evento de webhook, tick de cron, transição de estado anterior> |
| **Sai quando** | <condição de saída / estado final> |
| **Entrada (input)** | <dados que recebe e de onde> |
| **Saída (output)** | <dados/efeitos que produz> |

## 3. Casos excepcionais

> O paper (§3.1, Figura 1) trata exceção como informação de primeira
> classe do card. É o que mais escapa em busca por keyword.

- <falha 1> → <o que acontece>
- <falha 2> → <o que acontece>

## 4. Stages vizinhos

| Relação | Stage | Via |
|---|---|---|
| antecede | `<stage-id>` | <chamada direta \| estado compartilhado> |
| sucede | `<stage-id>` | <...> |
| acoplado por estado | `<stage-id>` | `<state-id>` |

> Acoplamento por estado é o que o grafo de imports **não** mostra.
> Preencher esta linha é o que faz o passo 2 do BGPD funcionar; deixá-la
> vazia é o modo de falha mais comum deste template.

## Unidades (L3)

> Uma entrada por símbolo que implementa este comportamento. `anchor_sha`
> é preenchido por `behavior-sync.sh --write` — **não escreva à mão**.
> Corpo (invariantes, excerto) só quando não é óbvio pelo resumo: R1,
> progressive disclosure.

- id: `<unit-id>`
  anchor: `<path>#<símbolo>`
  anchor_sha: `?`
  status: active
  evidence: `<story-id>`
  resumo: <1 linha — o que este símbolo faz *neste* stage>

- id: `<unit-id-2>`
  anchor: `<path>#<símbolo>`
  anchor_sha: `?`
  status: active
  evidence: `<story-id>`
  resumo: <...>

## Notes

<Apenas o que não é dedutível das âncoras: invariante não óbvia, motivo de
uma entrada ter sido congelada, comportamento removido e quando. ≤5 linhas.>
