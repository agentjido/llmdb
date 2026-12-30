# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).
This project uses [Calendar Versioning](https://calver.org/) with the format `YYYY.MM.PATCH`.

<!-- changelog -->

## [2026.12.4](https://github.com/agentjido/llmdb/compare/2026.12.3...2026.12.4) (2026-12-30)
### Breaking Changes:

* return :unknown_provider from model/3 exact lookups for an unknown provider (#502) by mikehostetler

* return :unknown_provider from Spec.resolve/2 for an unknown atom provider (#501) by mikehostetler

* return :unknown_provider for an unknown provider in every model spec form (#500) by mikehostetler



### Features:

* providers: add Anubis Router OpenAI-compatible runtime metadata (#519) by Anubis Router

* providers: add bf16.ai runtime and catalog metadata (#505) by FiendSaws

* providers: add GreenPT chat execution for two catalog models (#506) by Robert Keus

* providers: add Scrokroad OpenAI-compatible runtime metadata (#497) by PEDRO NETO

* providers: add TrustedRouter runtime metadata (#498) by jperla

* providers: add Hopscotch runtime metadata (#475) by robpalumbowow

* providers: add Beiluo API catalog metadata (#474) by feng2026-3

* providers: add Vooqi API catalog-only metadata (#469) by feng2026-3

* agents: add catalog check commands and model metadata skills (#473) by mikehostetler

* openai: catalog Healthcare pricing for GPT-6.2 Astra, Sol and GPT-6 Astra (#467) by houllette

### Bug Fixes:

* package: point Hex links to jido.run (#514) by mikehostetler

* deps: bump Mint to 1.12.2 for EEF-CVE-2026-155482 (#512) by mikehostetler

* trustedrouter: correct pool limits and add verified operation routes (#509) by mikehostetler

* providers: show the MartLLM name and use api.martllm.com for uberllm (#483) by al-global-tech

* accept provider strings and parse format names in lookups (#492) by mikehostetler

* hopscotch: mark GLM-5.3 as unable to force a named function (#482) by mikehostetler

* npm: share more repeated metadata across provider modules (#481) by mikehostetler

* catalog: verify refreshed inputs and add Claude 5.6 pricing (#477) by mikehostetler

* align model execution metadata with recorded provider requests (#465) by mikehostetler

## [2026.12.3](https://github.com/agentjido/llmdb/compare/2026.12.2...2026.12.3) (2026-12-18)




### Features:

* google: add Gemini Helium for Google and Vertex AI (#464) by mikehostetler

* catalog: compile MessagePack CDB directly from pinned sources (#457) by mikehostetler

## [2026.12.2](https://github.com/agentjido/llmdb/compare/2026.12.1...2026.12.2) (2026-12-15)




### Features:

* catalog: index the full offline catalog and verify release artifacts (#444) by mikehostetler

### Bug Fixes:

* deps: require Mint 1.12.1 and refresh Hex and npm locks (#455) by mikehostetler

* deps: bump Mint to 1.12.1 and refresh compatible dependencies by mikehostetler

## [2026.12.1](https://github.com/agentjido/llmdb/compare/2026.12.0...2026.12.1) (2026-12-13)




### Features:

* openai: catalog GPT-6.3 Astra and persistent reasoning (#452) by houllette

* providers: add verified Nodecode runtime metadata (#447) by ThomShark

* support local model aliases by mikehostetler

* openai: catalog GPT-5.6 Cyber and GPT-5.5 Cyber Preview (#446) by houllette

### Bug Fixes:

* deps: update Decimal, HPAX, and Mint for Hex advisories (#451) by mikehostetler

* scaleway & Albert whisper transcription (#449) by Julien

## [2026.12.0](https://github.com/agentjido/llmdb/compare/2026.11.6...2026.12.0) (2026-12-04)




### Features:

* bedrock: add Amazon Ergo 1.0 (#433) by adriencohen

* add SubQ Snap and Savant to the catalog (#427) by houllette

### Bug Fixes:

* bedrock: align prices with the AWS price list (#434) by adriencohen

### Performance Improvements:

* hash the snapshot and configuration digests while walking the document (#424) by azmaveth

* reduce retained memory for the full Elixir catalog (#418) by mikehostetler

## [2026.11.6](https://github.com/agentjido/llmdb/compare/2026.11.5...2026.11.6) (2026-11-23)




## [2026.11.5](https://github.com/agentjido/llmdb/compare/2026.11.4...2026.11.5) (2026-11-23)




### Features:

* catalog: expose provider-specific Flex eligibility (#404) by houllette

### Bug Fixes:

* reduce npm catalog size and gate metadata publication (#413) by mikehostetler

* catalog: normalize experimental mode keys before merging (#407) by mikehostetler

* catalog: preserve Flex eligibility with cached prices (#406) by mikehostetler

* catalog: handle retired Grok model and LLM API drift (#405) by mikehostetler

* bedrock: record Nova Sonic retirement and successor (#403) by houllette

* bedrock: record Nova Lite and Nova Pro batch support (#402) by houllette

## [2026.11.4](https://github.com/agentjido/llmdb/compare/2026.11.3...2026.11.4) (2026-11-18)




### Features:

* providers: add UberLLM OpenAI-compatible runtime metadata (#393) by PSA-Team-source

## [2026.11.3](https://github.com/agentjido/llmdb/compare/2026.11.2...2026.11.3) (2026-11-17)




### Features:

* openai: add GPT-6.2 Astra and Sol (#397) by mikehostetler

* google: add Gemini 4 Hydrogen metadata (#396) by mikehostetler

## [2026.11.2](https://github.com/agentjido/llmdb/compare/2026.11.1...2026.11.2) (2026-11-12)




### Features:

* google: add Gemini Decision 1 (#392) by neilberkman

* google: add Gemini 4 Carbon metadata (#391) by neilberkman

* anthropic: add Claude Fable 5.2 metadata (#390) by neilberkman

## [2026.11.1](https://github.com/agentjido/llmdb/compare/2026.11.0...2026.11.1) (2026-11-09)




### Features:

* add rerank execution metadata (#385) by mikehostetler

* add Superlinked SIE catalog source (#384) by mikehostetler

### Bug Fixes:

* preserve runtime metadata in custom providers (#389) by Julien

* openai: price text-embedding models per million tokens (#386) by Nicolas Fabbro

* keep local snapshot builds out of pull requests (#388) by mikehostetler

* automate conflict-free snapshot integration (#381) by mikehostetler

## [2026.11.0](https://github.com/agentjido/llmdb/compare/2026.10.7...2026.11.0) (2026-11-03)




### Features:

* providers: add Albert API model metadata (#379) by Julien

* providers: add Opper OpenAI-compatible runtime metadata (#372) by Felixkw12

### Bug Fixes:

* openai: add GPT-6.1 Terra metadata (#375) by mikehostetler

* minimax: codify M2 retirement and M2.5/M2.7 retirement schedule (#374) by Gilbert

* correct OpenAI GPT-6.1 Terra metadata and routing by Julien

## [2026.10.7](https://github.com/agentjido/llmdb/compare/2026.10.6...2026.10.7) (2026-10-26)




### Features:

* inference: add Inference.net model catalog (#371) by mikehostetler

* inference: add Inference.net catalog by mikehostetler

* cheaperinference: add provider catalog (#370) by mikehostetler

### Bug Fixes:

* update catalog tests for refreshed upstream metadata (#369) by Arman Mirkazemi

## [2026.10.6](https://github.com/agentjido/llmdb/compare/2026.10.5...2026.10.6) (2026-10-22)




### Bug Fixes:

* deepinfra: update GLM-5.3-Flash prices (#368) by mikehostetler

* enrich: copy native Claude reasoning metadata to hosted entries (#367) by neilberkman

* deepinfra: restore default price selection (#364) by mikehostetler

* deepinfra: apply active token price discounts (#363) by mikehostetler

## [2026.10.5](https://github.com/agentjido/llmdb/compare/2026.10.4...2026.10.5) (2026-10-14)




### Features:

* reflection: add Beam provider and model metadata (#360) by mikehostetler

## [2026.10.4](https://github.com/agentjido/llmdb/compare/2026.10.3...2026.10.4) (2026-10-14)




### Features:

* meta: add Muse Wonder metadata and cached model discovery (#358) by mikehostetler

* google: add Gemini 4 Argon metadata (#357) by neilberkman

### Bug Fixes:

* openrouter: price Mistral Medium 3.5 cache reads (#356) by mikehostetler

## [2026.10.3](https://github.com/agentjido/llmdb/compare/2026.10.2...2026.10.3) (2026-10-12)




### Features:

* azure: add Microsoft-Decision-1 evaluation metadata (#349) by neilberkman

* azure: add Microsoft Decision 1 evaluation metadata by neilberkman

### Bug Fixes:

* expose Sonnet 5.5 between-tools thinking mode (#353) by mikehostetler

* correct DeepInfra model lifecycle metadata (#352) by mikehostetler

## [2026.10.2](https://github.com/agentjido/llmdb/compare/2026.10.1...2026.10.2) (2026-10-09)




### Features:

* providers: add LLM API metadata and shared chat contracts (#347) by denys-rekun

### Bug Fixes:

* anthropic: complete cache TTL and token pricing metadata (#348) by mikehostetler

## [2026.10.1](https://github.com/agentjido/llmdb/compare/2026.10.0...2026.10.1) (2026-10-08)




### Features:

* add StepFun runtime and audio model support (#345) by mikehostetler

### Bug Fixes:

* deps: update Zoi to 0.18.11 by dependabot[bot]

## [2026.10.0](https://github.com/agentjido/llmdb/compare/2026.9.8...2026.10.0) (2026-10-06)




### Features:

* add OpenAI Decisions model contract (#343) by mikehostetler

## [2026.9.8](https://github.com/agentjido/llmdb/compare/2026.9.7...2026.9.8) (2026-09-29)




### Features:

* openai: add DevDay model metadata and pricing (#341) by mikehostetler

* google_vertex: add Gemini Embedding 2 (#340) by Dekkon

* add verified OrcaRouter runtime metadata (#339) by mikehostetler

## [2026.9.7](https://github.com/agentjido/llmdb/compare/2026.9.6...2026.9.7) (2026-09-25)




### Bug Fixes:

* use Responses API for GPT-6 Luna and Sol (#338) by mikehostetler

## [2026.9.6](https://github.com/agentjido/llmdb/compare/2026.9.5...2026.9.6) (2026-09-25)




### Features:

* providers: add Requesty OpenAI-compatible runtime metadata (#335) by Thibaultjaigu

* pricing: add context, cache, and time-dependent tariffs (#334) by houllette

## [2026.9.5](https://github.com/agentjido/llmdb/compare/2026.9.4...2026.9.5) (2026-09-22)




### Features:

* providers: add A2Agent OpenAI-compatible model catalog (#329) by a2agent

### Bug Fixes:

* deps: update mint for security advisory by mikehostetler

## [2026.9.4](https://github.com/agentjido/llmdb/compare/2026.9.3...2026.9.4) (2026-09-18)




### Features:

* catalog Jev evaluation models on gateways (#331) by mikehostetler

## [2026.9.3](https://github.com/agentjido/llmdb/compare/2026.9.2...2026.9.3) (2026-09-17)




### Features:

* catalog: add TypeSafe Jev evaluation models (#327) by mikehostetler

* catalog: add TypeSafe Jev evaluation models by mikehostetler

## [2026.9.2](https://github.com/agentjido/llmdb/compare/2026.9.1...2026.9.2) (2026-09-15)




### Bug Fixes:

* catalog: resolve prefixed model IDs with provider prefix rules (#326) by Yannis Weishaupt

* deps: update usage_rules to 1.2.8 (#325) by mikehostetler

* deps: update igniter to 0.8.4 (#324) by mikehostetler

* deps: update Mint to 1.10.0 by mikehostetler

## [2026.9.1](https://github.com/agentjido/llmdb/compare/2026.9.0...2026.9.1) (2026-09-03)




### Features:

* google: add Gemini 3.8 Flash (#320) by mikehostetler

* openai: add GPT-6 Astra limited-access metadata (#322) by mikehostetler

## [2026.9.0](https://github.com/agentjido/llmdb/compare/2026.8.4...2026.9.0) (2026-09-01)




### Features:

* anthropic: add Claude Fable 5.1 (#319) by mikehostetler

* providers: add MiniMax image-01 model to catalog by Gilbert

### Bug Fixes:

* openai: add GPT-5 Search API pricing by mikehostetler

* publish immutable catalog generations (#312) by mikehostetler

## [2026.8.4](https://github.com/agentjido/llmdb/compare/2026.8.3...2026.8.4) (2026-08-23)




### Bug Fixes:

* read release version from changelog by github-actions[bot]

* harden releases and reduce npm package size by mikehostetler

* correct release provenance and changelog links by github-actions[bot]

## [2026.8.3](https://github.com/agentjido/llmdb/compare/2026.8.2...2026.8.3) (2026-08-17)




### Features:

* add provider-sharded npm package by mikehostetler

### Bug Fixes:

* make snapshot history incremental by mikehostetler

* add GLM-5.3 to Z.AI Coding Plan by mikehostetler

## [2026.8.2](https://github.com/agentjido/llmdb/compare/2026.8.1...2026.8.2) (2026-08-12)




### Features:

* add xAI Grok 4.6 metadata (#299) by mikehostetler

## [2026.8.1](https://github.com/agentjido/llmdb/compare/2026.8.0...2026.8.1) (2026-08-11)




### Features:

* sort models by size (#295) by mikehostetler

* filter models by architecture (#294) by mikehostetler

## [2026.8.0](https://github.com/agentjido/llmdb/compare/2026.7.5...2026.8.0) (2026-08-10)




## [2026.7.5](https://github.com/agentjido/llmdb/compare/2026.7.4...2026.7.5) (2026-07-31)




### Bug Fixes:

* support catalog preload and cold string lookup (#290) by mikehostetler

## [2026.7.4](https://github.com/agentjido/llmdb/compare/2026.7.3...2026.7.4) (2026-07-31)




### Bug Fixes:

* openrouter: consolidate alias targets (#288) by mikehostetler

## [2026.7.3](https://github.com/agentjido/llmdb/compare/2026.7.2...2026.7.3) (2026-07-25)




### Bug Fixes:

* update Moonshot Kimi metadata by mikehostetler

## [2026.7.2](https://github.com/agentjido/llmdb/compare/2026.7.1...2026.7.2) (2026-07-16)




### Features:

* add opt-in sparse snapshot v2 (#277) by mikehostetler

### Bug Fixes:

* bound snapshot atom creation (#266) by mikehostetler

* restore documented model lookup forms (#262) by mikehostetler

* apply filters to custom catalog entries (#261) by mikehostetler

* invalidate reloads on semantic changes (#260) by mikehostetler

* scope dotenv loading to metadata pulls (#259) by mikehostetler

* deps: update Mint for CVE-2026-59249 by mikehostetler

## [2026.7.1](https://github.com/agentjido/llmdb/compare/2026.7.0...2026.7.1) (2026-07-14)




### Bug Fixes:

* deps: update plug to 1.20.3 by github-actions[bot]

* refresh latest model catalog metadata by github-actions[bot]

* add OpenAI o3 snapshot deprecations by mikehostetler

* add OpenAI GPT-5 snapshot deprecations by mikehostetler

## [2026.7.0](https://github.com/agentjido/llmdb/compare/2026.6.4...2026.7.0) (2026-07-05)




### Bug Fixes:

* add OpenCode Zen execution metadata (#231) by mikehostetler

* add opencode zen execution metadata by mikehostetler

* add Moonshot execution metadata by mikehostetler

* add NEAR AI execution metadata overrides by mikehostetler

* update OpenAI GPT-5 response protocols by mikehostetler

## [2026.6.4](https://github.com/agentjido/llmdb/compare/2026.6.3...2026.6.4) (2026-06-25)




### Bug Fixes:

* correct runtime metadata for req_llm compatibility (#221) by mikehostetler

* start OTP-compatible application supervisor by Andrew Timberlake

## [2026.6.3](https://github.com/agentjido/llmdb/compare/2026.6.2...2026.6.3) (2026-06-20)




### Features:

* Adds Azure DeepSeek V4 pricing data (#214) by ycastorium

### Bug Fixes:

* update minimax m3 token limits by mikehostetler

* preserve models.dev provider api urls by mikehostetler

## [2026.6.2](https://github.com/agentjido/llmdb/compare/2026.6.1...2026.6.2) (2026-06-14)




## [2026.6.1](https://github.com/agentjido/llmdb/compare/2026.6.0...2026.6.1) (2026-06-11)




### Features:

* evolve model pricing and capability metadata by mikehostetler

### Bug Fixes:

* update xai model metadata by github-actions[bot]

* update openrouter metadata capture by github-actions[bot]

* update amazon bedrock metadata by github-actions[bot]

* update azure model metadata by github-actions[bot]

* update google vertex model metadata by github-actions[bot]

* update google model metadata by github-actions[bot]

* update anthropic model metadata by github-actions[bot]

* update openai lifecycle metadata by github-actions[bot]

## [2026.6.0](https://github.com/agentjido/llmdb/compare/2026.5.2...2026.6.0) (2026-06-09)




### Features:

* add Claude Fable 5 metadata (#211) by mikehostetler

* add llm metadata verification skill by github-actions[bot]

## [2026.5.2](https://github.com/agentjido/llmdb/compare/2026.5.1...2026.5.2) (2026-05-28)




### Bug Fixes:

* clean release hygiene by github-actions[bot]

## [2026.5.1](https://github.com/agentjido/llmdb/compare/2026.5.0...2026.5.1) (2026-05-20)




### Features:

* openrouter: detect embeddings and correct overlays by mikehostetler

* deprecate deepseek-chat/reasoner, add v4-flash and v4-pro (#181) by Kasun Vithanage

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* fail metadata pull on source errors by github-actions[bot]

* unblock google metadata refresh by github-actions[bot]

* deprecate Gemini 3.1 Flash Lite Preview by mikehostetler

* harden metadata publish validation by github-actions[bot]

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.5.0](https://github.com/agentjido/llmdb/compare/2026.4.8...2026.5.0) (2026-05-08)




### Features:

* openrouter: detect embeddings and correct overlays by mikehostetler

* deprecate deepseek-chat/reasoner, add v4-flash and v4-pro (#181) by Kasun Vithanage

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* harden metadata publish validation by github-actions[bot]

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.8](https://github.com/agentjido/llmdb/compare/2026.4.7...2026.4.8) (2026-04-29)




### Features:

* deprecate deepseek-chat/reasoner, add v4-flash and v4-pro (#181) by Kasun Vithanage

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* harden metadata publish validation by github-actions[bot]

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.7](https://github.com/agentjido/llmdb/compare/2026.4.6...2026.4.7) (2026-04-27)




### Features:

* deprecate deepseek-chat/reasoner, add v4-flash and v4-pro (#181) by Kasun Vithanage

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* harden metadata publish validation by github-actions[bot]

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.6](https://github.com/agentjido/llmdb/compare/2026.4.5...2026.4.6) (2026-04-23)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* harden metadata publish validation by github-actions[bot]

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.5](https://github.com/agentjido/llmdb/compare/2026.4.4...2026.4.5) (2026-04-21)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* harden metadata publish validation by github-actions[bot]

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.4](https://github.com/agentjido/llmdb/compare/2026.4.3...2026.4.4) (2026-04-19)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.3](https://github.com/agentjido/llmdb/compare/2026.4.2...2026.4.3) (2026-04-16)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.2](https://github.com/agentjido/llmdb/compare/2026.4.1...2026.4.2) (2026-04-14)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Support model specific base_url (#86) by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* preserve sparse overlay intent across merges by mikehostetler

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.1](https://github.com/agentjido/llmdb/compare/2026.4.0...2026.4.1) (2026-04-08)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add llmfit sidecar enrichment for hf metadata by mikehostetler

* cut over metadata history to snapshot store by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* add Azure AI Foundry source module by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* update model metadata (3 new, 42 updated) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* exclude chatgpt-4o-latest from OpenAI catalog (#172) by Jonathan Schweder

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* satisfy dialyzer for snapshot tasks by mikehostetler

* clarify initial history seed failures by mikehostetler

* align azure provider metadata by ycastorium

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* sync model history for current metadata by github-actions[bot]

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.4.0](https://github.com/agentjido/llmdb/compare/2026.3.3...2026.4.0) (2026-04-01)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add llmfit sidecar enrichment for hf metadata by mikehostetler

* cut over metadata history to snapshot store by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* add Azure AI Foundry source module by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* update model metadata (3 new, 42 updated) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* providers: adding snapshop.json by Julien

* providers: Add novita_ai and scaleway base_url, also add embedding models in novita_ai by Julien

* ci: keep snapshot automation reproducible by github-actions[bot]

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* satisfy dialyzer for snapshot tasks by mikehostetler

* clarify initial history seed failures by mikehostetler

* align azure provider metadata by ycastorium

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* sync model history for current metadata by github-actions[bot]

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.3.3](https://github.com/agentjido/llmdb/compare/2026.3.2...2026.3.3) (2026-03-23)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add llmfit sidecar enrichment for hf metadata by mikehostetler

* cut over metadata history to snapshot store by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* add Azure AI Foundry source module by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* update model metadata (3 new, 42 updated) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* align zenmux caching and refresh snapshot by mikehostetler

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* satisfy dialyzer for snapshot tasks by mikehostetler

* clarify initial history seed failures by mikehostetler

* align azure provider metadata by ycastorium

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* sync model history for current metadata by github-actions[bot]

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.3.2](https://github.com/agentjido/llmdb/compare/2026.3.1...2026.3.2) (2026-03-14)




### Features:

* cut over metadata history to snapshot store (#158) by mikehostetler

* add llmfit sidecar enrichment for hf metadata by mikehostetler

* cut over metadata history to snapshot store by mikehostetler

* add Azure AI Foundry source module (#146) by ycastorium

* add Azure AI Foundry source module by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* update model metadata (3 new, 42 updated) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* pass token to release snapshot fetch by mikehostetler

* allow stale history in CI checks by mikehostetler

* align local and published history metadata by mikehostetler

* use tar for history bundle archives by mikehostetler

* use unique immutable release tags by mikehostetler

* support immutable GitHub releases for snapshots by mikehostetler

* accept gh release stdout when publishing by mikehostetler

* avoid struct access in llmfit enrichment by mikehostetler

* satisfy dialyzer for snapshot tasks by mikehostetler

* clarify initial history seed failures by mikehostetler

* align azure provider metadata by ycastorium

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* sync model history for current metadata by github-actions[bot]

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.3.1](https://github.com/agentjido/llmdb/compare/2026.3.0...2026.3.1) (2026-03-10)




### Features:

* add Azure AI Foundry source module (#146) by ycastorium

* add Azure AI Foundry source module by ycastorium

* update model metadata (3 new, 42 updated) (#156) by github-actions[bot]

* update model metadata (3 new, 42 updated) by github-actions[bot]

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* align azure provider metadata by ycastorium

* remove unreachable history recovery clauses by mikehostetler

* simplify metadata refresh and history recovery by mikehostetler

* sync model history for current metadata by github-actions[bot]

* align metadata history sync with committed metadata by mikehostetler

* sync model history for current metadata (#150) by mikehostetler

* update model metadata for 5 provider(s) (#141) by github-actions[bot]

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.3.0](https://github.com/agentjido/llmdb/compare/2026.2.9...2026.3.0) (2026-03-03)




### Features:

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 9 provider(s) (#134) by github-actions[bot]

* include OpenRouter in mix llm_db.pull sources (#139) by mikehostetler

* pull: wire openrouter source into llm_db.pull by mikehostetler

* ci: tolerate squash-merged metadata history drift by mikehostetler

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.9](https://github.com/agentjido/llmdb/compare/2026.2.8...2026.2.9) (2026-02-27)




### Features:

* add spec-aware history sync API and runtime reader (#129) by mikehostetler

* history: add git backfill task and initial history dataset by mikehostetler

* history: add spec-aware history sync and runtime reader by mikehostetler

* Use canonical costs for dated models (#132) by ycastorium

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 9 provider(s) (#133) by github-actions[bot]

* history: resolve dialyzer warnings in sync tasks by mikehostetler

* history: stabilize CI history checks and refresh artifacts by mikehostetler

* history: harden cache init and sync bootstrap by mikehostetler

* history: serialize first-load index refresh by mikehostetler

* spec: use amazon_bedrock provider and add missing inference profile prefixes (#130) by stevehodgkiss

* resolve Bedrock inference profile prefixes in Store.model/2 by stevehodgkiss

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.8](https://github.com/agentjido/llmdb/compare/2026.2.7...2026.2.8) (2026-02-20)




### Features:

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 25 provider(s) (#126) by github-actions[bot]

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.7](https://github.com/agentjido/llmdb/compare/2026.2.6...2026.2.7) (2026-02-17)




### Features:

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 19 provider(s) (#125) by github-actions[bot]

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.6](https://github.com/agentjido/llmdb/compare/2026.2.5...2026.2.6) (2026-02-16)




### Features:

* build: add --check flag and guardrails to prevent editing generated files (#120) by mikehostetler

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 30 provider(s) (#122) by github-actions[bot]

* clean up llm_db install task copy by mikehostetler

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.5](https://github.com/agentjido/llmdb/compare/2026.2.4...2026.2.5) (2026-02-11)




### Features:

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 18 provider(s) (#117) by github-actions[bot]

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.4](https://github.com/agentjido/llmdb/compare/2026.2.3...2026.2.4) (2026-02-09)




### Features:

* add flexible lifecycle extension for models (#110) by mikehostetler

* add flexible lifecycle extension for models by mikehostetler

* add Groq speech-to-text models (whisper-large-v3, whisper-large-v3-turbo) (#114) by James Tippett

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 87 provider(s) (#115) by github-actions[bot]

* harden lifecycle API with boolean fallback, retires_at semantics, and non-map guard by mikehostetler

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.3](https://github.com/agentjido/llmdb/compare/2026.2.2...2026.2.3) (2026-02-05)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 20 provider(s) (#113) by github-actions[bot]

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.2](https://github.com/agentjido/llmdb/compare/2026.2.1...2026.2.2) (2026-02-02)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* add grok-imagine-image pricing via local TOML override (#106) by Victor

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.1](https://github.com/agentjido/llmdb/compare/2026.2.0...2026.2.1) (2026-02-01)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 3 provider(s) (#104) by github-actions[bot]

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.2.0](https://github.com/agentjido/llmdb/compare/2026.1.5...2026.2.0) (2026-02-01)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* proper metadata for grok-imagine-image (#103) by Victor

* add xai image model metadata by Victor

* correct grok-imagine-image pricing by Victor

* add grok-imagine-image input image pricing by Victor

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.1.5](https://github.com/agentjido/llmdb/compare/2026.1.4...2026.1.5) (2026-01-30)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 17 provider(s) (#102) by github-actions[bot]

* add explicit wire.protocol metadata for OpenAI models (#101) by Victor

* explicitly define metadata for modern OpenAI models, fix #100 by Victor

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.1.4](https://github.com/agentjido/llmdb/compare/2026.1.3...2026.1.4) (2026-01-28)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* test environment (#98) by Victor

* clear config before each test by Victor

* allow provider names to start with a digit (302ai is a legitimate provider) by Victor

* update model metadata for 3 provider(s) (#97) by github-actions[bot]

* add pricing metadata, close #93 (#96) by Victor

* add pricing information for gemini-3-pro-image-preview by Victor

* add pricing for gpt-3.5-turbo-16k by Victor

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.1.3](https://github.com/agentjido/llmdb/compare/2026.1.2...2026.1.3) (2026-01-28)




### Features:

* Add pricing and billing support for tool usage (#92) by Victor

* Initial billing support for tool usage by Victor

* add metadata and pricing for OpenAI image generation models by Victor

* add Pricing and Billing guide by Victor

* Support model specific base_url (#86) by meanderingstream

* add model specific base_url configuration by meanderingstream

* Add documentation for model base_url by meanderingstream

* Add Cohere models to Bedrock (#90) by ycastorium

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 84 provider(s) (#94) by github-actions[bot]

* remove cost.image to pricing component conversion by Victor

* correct Google cache and embedding pricing by Victor

* handle string id_key for atom maps by Victor

* clear :filter env in test setup to prevent pollution by Victor

* Elixir 1.20.0-rc.1 warnings by Victor

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.1.2](https://github.com/agentjido/llmdb/compare/2026.1.1...2026.1.2) (2026-01-26)




### Features:

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 20 provider(s) (#85) by github-actions[bot]

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.1.1](https://github.com/agentjido/llmdb/compare/2026.1.0...2026.1.1) (2026-01-19)




### Features:

* metadata: add Zenmux API key to build metadata workflow by mikehostetler

* providers: add support for Zenmux provider (#75) by youfun

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 67 provider(s) (#84) by github-actions[bot]

* add metadata for grok-4-0709 and grok-4-1-fast-reasoning (#83) by Victor

* Add mising metadata for grok-4-0709 and grok-4-1-fast-reasoning by Victor

* update model metadata for 8 provider(s) (#79) by github-actions[bot]

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2026.1.0](https://github.com/agentjido/llmdb/compare/2025.12.4...2026.1.0) (2026-01-05)




### Features:

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 13 provider(s) (#72) by github-actions[bot]

* keep OpenRouter models under :openrouter with full IDs (#70) by mikehostetler

* update model metadata for 17 provider(s) (#71) by github-actions[bot]

* update model metadata for 15 provider(s) (#65) by github-actions[bot]

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2025.12.4](https://github.com/agentjido/llmdb/compare/2025.12.3...2025.12.4) (2025-12-26)




### Features:

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* Don't load env files if .env is a directory (#64) by sezaru

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2025.12.3](https://github.com/agentjido/llmdb/compare/2025.12.2...2025.12.3) (2025-12-22)




### Features:

* add wire.protocol and constraints metadata fields (#59) by mikehostetler

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 12 provider(s) (#61) by github-actions[bot]

* inherit custom config from app env in Runtime.compile/1 (#58) by Nils

* update model metadata for 51 provider(s) (#57) by github-actions[bot]

* round cost values to six decimal places in OpenRouter by mikehostetler

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

### Improvements:

* Add gemini-2.5-flash-image and gemini-2.5-flash-lite (#60) by Victor

## [2025.12.2](https://github.com/agentjido/llmdb/compare/2025.12.1...2025.12.2) (2025-12-17)




### Features:

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* update model metadata for 5 provider(s) (#55) by github-actions[bot]

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

## [2025.12.1](https://github.com/agentjido/llmdb/compare/2025.12.0...2025.12.1) (2025-12-17)




### Features:

* add hex_dry_run option and version bump commit to release workflow by mikehostetler

* sort JSON keys for deterministic output (#51) by mikehostetler

* sort JSON keys for deterministic output by mikehostetler

* add git_hooks integration for code quality enforcement (#42) by mikehostetler

### Bug Fixes:

* add fetch-tags option and debug output to release workflow by mikehostetler

* fetch tags explicitly in release workflow by mikehostetler

* update model metadata for 69 provider(s) (#50) by github-actions[bot]

* disable git hooks in CI workflow by mikehostetler

* use commit-message instead of invalid commit-message-path by mikehostetler

* restrict llm_db.build and llm_db.pull tasks to llm_db project only (#49) by mikehostetler

## [2025.12.0](https://github.com/agentjido/llmdb/compare/v2025.11.18...2025.12.0) - 2025-12-17

### Changed

- Updated model data from upstream sources (includes Gemini 3 Pro Preview)
- JSON snapshot keys are now sorted for deterministic output (#51)
- Added git_hooks integration for code quality enforcement (#42)
- Restricted `llm_db.build` and `llm_db.pull` tasks to llm_db project only (#49)

## [2025.11.18-preview] - 2025-11-18

### Added

- New models available: GPT 5.1 (OpenAI) and Gemini 3 (Google)
- Provider alias system to enable single implementation handling models from multiple LLMDB providers
  - New `alias_of` field in Provider struct points aliased provider to primary implementation
  - `LLMDB.Store.models/1` now searches aliased providers when looking up by provider ID
  - `LLMDB.Store.model/2` normalizes provider field back to requested provider for aliased models
  - First implementation: `google_vertex_anthropic` aliases to `google_vertex` for Claude models on Vertex AI
- `provider_model_id` field for AWS Bedrock inference profile models that require API-specific identifiers
  - Enables models to use canonical IDs (e.g., `anthropic.claude-haiku-4-5-20251001-v1:0`) while making API calls with inference profile prefixes (e.g., `us.anthropic.claude-haiku-4-5-20251001-v1:0`)
  - Addresses AWS requirement: "Invocation of model ID [...] with on-demand throughput isn't supported. Retry your request with the ID or ARN of an inference profile"
  - Applied to: Claude Haiku 4.5, Claude Sonnet 4.5, Claude Opus 4.1, Llama 3.3 70B, Llama 3.2 3B
- `.env.example` file for environment variable configuration

### Changed

- Snapshot JSON is now pretty-printed for easier diffing
- Updated Zoi dependency to version 0.10.7
- Updated Dotenvy dependency to version 1.1
- ModelsDev transformer now auto-sets `streaming.tool_calls: true` when `tool_call: true`
  - Reflects reality: 99%+ of tool-capable models support streaming tool calls
  - Eliminates need for model-specific TOML overrides for common case
  - Rare exceptions can override with `streaming.tool_calls: false` in TOML

### Fixed

- Claude Opus 4.1: Changed `provider_model_id` from `global.` to `us.` prefix - Opus 4.1 is only available with `us.` inference profile on AWS Bedrock, not `global.` like Haiku and Sonnet
- Claude Haiku 4.5 and Sonnet 4.5: Override `tools.strict=false` to disable object generation hack - waiting for native Anthropic JSON support instead
- Model spec parsing now handles ambiguous formats (specs with both `:` and `@` separators) by attempting provider validation to determine the correct format
- Removed overly strict character validation that rejected `@` in model IDs when using colon format and `:` in model IDs when using @ format

## [2025.11.14-preview] - 2025-11-14

### Added

- `LLMDB.Model.format_spec/1` function for converting model struct to provider:model string format
- Zai Coder provider and GLM models support
- Enhanced cost schema with granular multimodal and reasoning pricing fields:
  - `reasoning`: Cost per 1M reasoning/thinking tokens for models like o1, Grok-4
  - `input_audio`/`output_audio`: Separate audio input/output costs (e.g., Gemini 2.5 Flash, Qwen-Omni)
  - `input_video`/`output_video`: Video input/output cost support for future models
- ModelsDev source transformer now captures all cost fields from models.dev data
- OpenRouter source transformer maps `internal_reasoning` field to `reasoning` cost

### Changed

- Updated Zoi dependency to version 0.10.6
- Refactored loader to use dynamic snapshot retrieval
- Disabled schema validation in snapshot.json and TOML source files

### Fixed

- Cleaned up code quality issues
- Fixed application startup crash (`ArgumentError: not an already existing atom`) caused by race condition between build task and snapshot loading
- Fixed flaky tests in `LLMDB.EngineOverrideTest` by ensuring test isolation from global config
