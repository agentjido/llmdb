# Nodecode runtime data

Reviewed on 2026-12-10 against Nodecode's official API documentation and live
model catalog:

| Source | Evidence used |
| --- | --- |
| [Cyber v1 API docs](https://nodecode.ai/docs/cyber) | Base URL (`https://api.nodecode.ai/v1`), bearer authentication (`NODECODE_API_KEY`), wire paths (`/v1/chat/completions`, `/v1/responses`, `/v1/messages`), `nodecode-cyber-v1` model ID, context/output limits, reasoning output, vision, and tool calling |
| [Live models catalog](https://api.nodecode.ai/v1/models) | Live `nodecode-cyber-v1` context (`1,048,576`), max output (`131,072`), and USD per-million pricing (`$0.33` input, `$0.009` cached input, `$1.32` output) |
| [Pricing](https://nodecode.ai/docs/pricing#what-a-call-costs) | Per-token and cached-input pricing confirmation |
| [Zero Data Retention](https://nodecode.ai/zero-data-retention) | Memory-only ZDR architecture notes |

`NODECODE_API_KEY` is the existing LLMDB environment variable name imported from
`models.dev`. This overlay promotes `:nodecode` and `nodecode-cyber-v1` from
`catalog_only: true` to an executable OpenAI Chat Completions contract while
preserving the imported limits, modalities, and pricing from `models.dev`.

Chat Completions text streaming, strict JSON Schema / JSON object outputs,
streaming parallel strict tool calls, and `reasoning_effort` (`none`, `low`,
`medium`, `high`, `max`) were verified live against `https://api.nodecode.ai/v1`
on 2026-12-10.
