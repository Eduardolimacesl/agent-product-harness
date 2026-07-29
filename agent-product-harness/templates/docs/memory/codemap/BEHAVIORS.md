# Behavior Map — L1

> Nível **L1** do Behavior Map: modelo de execução do produto + índice de
> stages. Ponto de entrada do **BGPD** (Gate 0 de toda story).
>
> Protocolo: `<skill>/references/05-execution/16-behavior-map-protocol.md`.
> Origem: Wang et al. 2026, *Harness Handbook* (arXiv:2607.13285) §3.1.

## Como usar este arquivo

Você está aqui porque precisa descobrir **onde** um comportamento é
implementado, antes de escrever um plano. Não leia `behaviors/` inteiro.

1. Leia §1 e §2 abaixo e escolha os **stages-semente** cujo comportamento
   casa com o pedido.
2. Rode o traversal determinístico:
   `bash <skill>/references/scripts/behavior-localize.sh <stage-id> [<stage-id>…]`
3. Abra só os arquivos de stage que o script listou.
4. Verifique cada âncora contra a fonte atual antes de citá-la no plano.

## 1. Modelo de execução

<Uma descrição curta de como uma requisição atravessa o produto —
arquitetura, fronteiras (RSC/Server Action/rota), e onde o estado vive.
5–15 linhas. Derivado de `docs/spec/00-tech-spec.md`; não o duplique.>

```text
<TODO: fluxo macro, ex.:
request → proxy/auth → RSC render → (Server Action) → domínio →
persistência → invalidação de cache → re-render>
```

## 2. Índice de stages (L2)

> Ordenado pelo modelo de execução. `estados` lista os ids do State
> Register (`state-register.md`) que o stage lê ou escreve — é a coluna
> que o passo 2 do BGPD usa.

| # | Stage | Propósito (1 linha) | Estados (Z) | Arquivo |
|---|-------|---------------------|-------------|---------|
| 01 | `<stage-id>` | <...> | `<state-id>` | [`behaviors/<stage-id>.md`](behaviors/<stage-id>.md) |
| 02 | `<stage-id>` | <...> | — | [`behaviors/<stage-id>.md`](behaviors/<stage-id>.md) |

## 3. Cobertura (coverage record `Y`)

> O paper (§A.2.2, §B.4) exige que nada seja silenciosamente descartado:
> o que não foi classificado fica **visível**, não é forçado no stage mais
> próximo. `validate.sh` avisa quando esta seção fica desatualizada.

| Item | Situação | Desde |
|---|---|---|
| `<path ou símbolo>` | não reivindicado por nenhum stage | `<YYYY-MM-DD>` |
| `<stage-id>#<unit-id>` | `frozen` — âncora não revalida | `<YYYY-MM-DD>` |

## 4. Princípios (não editar sem PR ao harness)

- **R1 — Progressive disclosure.** Desça a L3 só quando a tarefa exigir.
- **R2 — Behavior–implementation alignment.** Âncora que não revalida vira
  `frozen` e sai da localização. O repositório é a autoridade.
