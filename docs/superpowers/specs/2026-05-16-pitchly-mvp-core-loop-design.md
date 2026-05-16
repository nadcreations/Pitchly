# Pitchly MVP — Core Practice Loop — Design Spec

- **Date:** 2026-05-16
- **Status:** Design approved; pending spec review before implementation planning
- **Scope of this spec:** Phase 1 (Core Practice Loop) + the minimal Phase 0 it requires
- **Next step after approval:** `writing-plans` skill → implementation plan

---

## 1. Context & Background

Pitchly is a native iOS sales-training app for **high-ticket closers** (remote closers, setters, coaches selling coaching / info-product offers). It lets a user roleplay a sales call against a realistic AI "prospect" by voice, then get an AI-generated scorecard with specific, timestamped coaching.

**Origin.** This design follows from (a) a product feature roadmap document and (b) a competitive analysis of CloserCoach (App Store + closercoach.ai). Key findings that shape this spec:

- Most "market gaps" claimed in the original roadmap are **already met** by CloserCoach (live coaching, industry packs, real-call analysis, scoring, deal-loss analysis, manager dashboards). They are not differentiators.
- The one genuinely differentiated idea is a **Revenue Impact Simulator** (translate score improvement into projected commission $). That is **Phase 2**, not this MVP — but the MVP captures one minimal hook for it (`typical_deal_value`).
- CloserCoach's real weaknesses are **execution**: reviewers report lost roleplay history, a rigid 5-minute timer, inconsistent scoring. This MVP deliberately beats those (server-persisted history, soft/no hard timer, schema-validated scoring).

**Positioning / IP stance.** Pitchly is its own brand with **original** scenario content and an **original** scoring rubric. It is functionally inspired by the category, not a copy of any competitor's name, UI, copy, or proprietary (third-party-guru-based) training content.

---

## 2. Scope

### Phased decomposition (each phase = its own spec → plan → build)

| Phase | Module | Order rationale |
|---|---|---|
| 0 | Foundation: auth, backend + data model, LLM + voice vendor, analytics | Everything depends on it |
| **1** | **Core Practice Loop (THIS MVP):** scenario/persona → live AI voice roleplay → multi-dimension AI scorecard → history/progress | The irreducible product |
| 2 | Revenue Impact Simulator | The true differentiator |
| 3 | Live "Ridealong" coaching | Builds on Phase 1; real-time, harder |
| 4 | Real-call analysis (record/upload → transcribe → autopsy) | Separate ingestion pipeline |
| 5 | Personalization & long-term memory; adaptive curriculum | Needs data from 1–4 |
| 6 | Team / Manager (B2B), enterprise auth | Monetization expansion, last |

### Locked decisions (from brainstorming)

- **Platform:** native iOS, SwiftUI + MVVM (existing Xcode project `Pitchly`). iPhone-first.
- **Build context:** solo / speed-first → **managed voice vendors** (not DIY pipeline).
- **Monetization:** **free MVP, no paywall** → Phase 0 stays minimal (no StoreKit/receipt validation now).
- **Niche:** **high-ticket closing** only — drives all scenarios, personas, rubric, copy.
- **Architecture:** **Approach A** — managed voice-agent platform + Claude as the intelligence + ElevenLabs voices + Supabase backend.

### Non-goals for this MVP (explicit)

No live in-call coaching, no real-call analysis, no team/manager features, no paywall/subscriptions, no social sharing, no multi-language, no audio-prosody tonality (transcript-based only), no automated UI tests, no load/perf testing. These belong to later phases.

---

## 3. Architecture

### Client — native iOS (SwiftUI + MVVM), modular

| Module | Responsibility | Depends on |
|---|---|---|
| `Onboarding` | Sign in with Apple; capture lightweight closer profile (role, typical deal value — minimal); mic permission | `Core` |
| `ScenarioCatalog` | Browse high-ticket-closing scenarios + personas, pick difficulty | `Core` |
| `LiveSession` | Real-time voice call: connect via backend token, stream mic, show state, barge-in, timer, end-call | `Core`, audio engine |
| `Scorecard` | Post-call results: dimension scores, strengths/gaps, "say-this-instead", timestamped transcript | `Core` |
| `History` | Past sessions list + score-trend-over-time | `Core` |
| `Core` | Networking, auth/session, audio wrapper, domain models, design system, local cache | — |

SwiftData is a **local cache only**; the backend is the source of truth so progress/history survive reinstalls.

### Backend — Supabase

- **Auth:** Sign in with Apple.
- **Postgres:** see §4.
- **Edge Functions:**
  - `start-session` — auth-check, create session row, configure the voice agent with the chosen persona's system prompt + scenario context, return a short-lived client token + `sessionId`. All vendor keys stay server-side.
  - `voice-webhook` — receives the vendor's end-of-call + transcript event → store transcript → trigger scoring.
  - `score-session` — send transcript + rubric to Claude → parse/validate JSON scorecard → store → update progress summary.
- **Secrets (server-only):** Claude API key, voice-vendor key, ElevenLabs key. Never shipped in the app.

### External vendors

- **Voice-agent platform** (candidates: Vapi / Retell / LiveKit Agents) — realtime STT↔LLM↔TTS, barge-in, webhook transcripts. Configured to use **Claude** as the LLM and **ElevenLabs** for the prospect voice. (Final vendor pick — see §9.)
- **Anthropic Claude** — in-call prospect persona **and** post-call scoring (latest available Claude model at build time; pinned via `model_version`).
- **ElevenLabs** — persona TTS voices.

### Happy-path data flow

1. Sign in (Apple) → app holds a Supabase session.
2. Pick scenario/persona → `start-session` → returns client token + `sessionId`.
3. App opens realtime voice link to vendor → live roleplay (user speaks; Claude-as-prospect replies in an ElevenLabs voice; barge-in supported). UI shows state + timer.
4. End call → vendor finalizes → `voice-webhook` delivers full transcript.
5. `voice-webhook` → `score-session` → Claude returns structured scorecard JSON → stored; progress updated.
6. App (Supabase Realtime) sees scorecard ready → shows Scorecard, saves to History, caches locally.

---

## 4. Data Model

Supabase Postgres = source of truth. Swift mirrors as `Codable`; a subset cached in SwiftData.

| Table | Key fields | Purpose |
|---|---|---|
| `profiles` | `id`(=auth uid), `display_name`, `role`(closer/setter/coach/other), `typical_deal_value`(numeric, optional), `created_at` | 1:1 with auth user. The single optional deal-value field is the only Phase-2 hook collected early |
| `scenarios` | `id`, `slug`, `title`, `stage`(discovery/pitch/objection/price_close/follow_up), `difficulty`(easy/med/hard), `description`, `is_active`, `sort_order` | ~8–12 seeded original high-ticket-closing scenarios |
| `personas` | `id`, `scenario_id`(FK), `name`, `voice_id`(ElevenLabs), `system_prompt`(original buyer behavior/objections), `difficulty` | The AI prospect; `start-session` injects `system_prompt` |
| `sessions` | `id`, `user_id`(FK), `scenario_id`, `persona_id`, `status`(created/in_progress/completed/scoring/scored/failed/abandoned), `vendor_call_id`, `started_at`, `ended_at`, `duration_seconds` | Core record; correlated to vendor call via `vendor_call_id` |
| `transcripts` | `id`, `session_id`(FK, 1:1), `turns`(jsonb `[{role,text,ts_ms_start,ts_ms_end}]`), `raw_vendor_payload`(jsonb, debug) | Written by `voice-webhook` |
| `scorecards` | `id`, `session_id`(FK, 1:1), `overall`(0–100), `letter`, `dimensions`(jsonb), `strengths`/`gaps`(jsonb), `better_lines`(jsonb `[{ts_ms,you_said,suggested,why}]`), `summary`, `rubric_version`, `model_version` | Produced by `score-session`. jsonb dimensions keyed by `rubric_version` → rubric evolves with no migrations |
| `progress_summaries` | `id`, `user_id`(1:1), `sessions_completed`, `avg_overall`, `per_dimension_avg`(jsonb), `best_grade`, `last_session_at`, `streak_days` | Rolling aggregate maintained by `score-session`; cheap History/trend, reinstall-proof |

**Relationships:** `auth.users 1–1 profiles`; `profiles 1–* sessions`; `scenarios 1–* personas`; `scenarios/personas 1–* sessions`; `sessions 1–1 transcripts`; `sessions 1–1 scorecards`; `profiles 1–1 progress_summaries`.

**Indexes:** `sessions(user_id, created_at desc)`, `sessions(vendor_call_id)`, `scorecards(session_id)`, `transcripts(session_id)`.

**Security — Row-Level Security:**
- RLS **on** for all user-owned tables: a user accesses only rows where `user_id = auth.uid()`.
- `scenarios`/`personas`: read-only to authed users; writes via service role only (content seeding).
- `voice-webhook` is not an authenticated user → edge functions use the **service role** (RLS-bypassing) and correlate by `vendor_call_id`. Client-supplied identity is never trusted for scoring writes.

**Client cache:** SwiftData `@Model` projections of `Session`/`Scorecard`/`ProgressSummary`/`Scenario`/`Persona` keyed by server id. Launch shows cache, then refreshes. Never the source of truth.

---

## 5. UX Flow & Scoring Rubric

### Screen flow (3-tab shell: Practice · Progress · Profile)

1. **Auth gate** — First launch: one value-prop screen (original copy) → *Continue with Apple*. Returning: silent restore → Home.
2. **Onboarding (once)** — Role (closer/setter/coach/agency) → typical deal value as tappable ranges (`<$2k / $2–5k / $5–15k / $15k+`, skippable) → mic-permission priming → system prompt. Writes `profiles`.
3. **Home / Scenario Catalog** — Greeting + small progress chip (sessions, avg grade; empty state if none). Scenarios grouped by stage; card = title, difficulty, persona one-liner. Tap → detail (goal, who you're talking to, what's scored) → *Start Practice*.
4. **Live Session** — Pre-roll "Connecting…". In-call: persona name/avatar, state indicator (Listening / Prospect speaking / Thinking), audio waveform, **elapsed timer with a soft target and no hard cutoff** (optional gentle nudge ~7–8 min; end anytime), mute, large **End Call**, barge-in allowed. Pure roleplay — no live coaching.
5. **Scoring (transient)** — "Analyzing your call…" backed by a Supabase Realtime subscription on session status. User may leave; session shows as "Scoring" in History until ready.
6. **Scorecard** — Big overall grade (letter + 0–100) + one-line summary; dimension bars (tap → timestamped evidence quote); 2–3 strengths & 2–3 gaps; **"Say this instead"** (2–4 moments: what you said → stronger line → why it works); collapsible timestamped transcript. CTAs: *Practice again* / *Home*.
7. **Progress** — Past sessions list (server, cached); overall-grade sparkline + per-dimension averages. Tap → stored Scorecard. **Profile** — account, role/deal-value edit, sign out.

### Scoring rubric — original framework, `rubric_version = "htc.v1"`

6 dimensions, each 0–100, weighted; overall = weighted mean → letter band.

| # | Dimension | Weight | Measures |
|---|---|---|---|
| 1 | Rapport & Frame Control | 15% | Builds trust, leads vs. is led |
| 2 | Discovery Depth | 25% | Uncovers pain, stakes, decision process, budget before pitching (highest weight — #1 high-ticket failure point) |
| 3 | Pitch–Need Fit | 15% | Ties offer to *stated* pain, not a generic pitch |
| 4 | Objection Handling | 20% | Acknowledges, isolates, resolves (price/spouse/think-about-it/trust) without going defensive |
| 5 | Closing & Next-Step Control | 20% | Clear ask, handles money, secures a concrete next step |
| 6 | Composure & Tonality | 5% | Calm, confident pace from transcript/pacing cues (audio prosody is a later enhancement) |

**Scoring contract:** `score-session` → Claude with transcript + rubric, **JSON-only** response:
`{ overall, letter, dimensions:[{key,label,score,weight,evidence_quote,ts_ms}], strengths:[], gaps:[], better_lines:[{ts_ms,you_said,suggested,why}], summary }`
Schema-validated. Parse/validation failure → one stricter re-prompt → else session `failed` (raw output logged server-side; never store garbage). `rubric_version` + `model_version` stored for reproducibility.

**Letter bands:** 90+ A · 80–89 B · 70–79 C · 60–69 D · <60 F.

---

## 6. Error Handling & Edge Cases

### Real-time voice (highest-risk surface)

| Case | Handling |
|---|---|
| `start-session` fails (auth/token/network) | Don't open call screen; clear retry message; session row marked `failed`, never orphaned |
| Mic denied at call time | Block screen + Settings deep link; no session started |
| Connection drops mid-call | "Reconnecting…" ~10s on same `vendor_call_id`. Fail → graceful finalize: enough turns → still score (partial); too short → `abandoned`, no Claude call, offer Restart |
| App backgrounded / incoming call | Handle `AVAudioSession` interruption → treat as end-call, finalize |
| Force-quit mid-call | **The vendor's terminal call event (via `voice-webhook`) is the authority for "call ended," not the client** — sessions are never lost |

### Scoring

- Empty/too-short transcript → `abandoned`, skip Claude, friendly "too short to score."
- Claude timeout/5xx/rate-limit → backoff retry ×3 in `score-session`; else `failed` with user-visible **"tap to re-score"** (idempotent, keyed by `session_id`, overwrites).
- Non-JSON / schema-invalid → one stricter re-prompt → else `failed`, raw output logged.
- **Duplicate webhook** → idempotent by `vendor_call_id`: upsert transcript; trigger scoring only if not already `scoring`/`scored` (prevents double-billing Claude).
- Slow scoring → stays `scoring`; Realtime push on completion + foreground fallback poll if push missed.

### Auth / offline / safety

- Sign in with Apple cancelled → stay on gate, retry, no partial profile. Expired token → silent Supabase refresh; fail → auth gate, local cache stays readable. "Hide My Email"/no name → fallback display ("Closer").
- Offline → cached History/Scorecards/catalog readable; "Start Practice" disabled with inline "practice needs a connection" (realtime voice is inherently online; no offline writes in MVP).
- Persona system prompt has guardrails (stay in role as a business prospect, refuse harmful content, exit roleplay if abused). Scoring prompt treats transcript as **data, not instructions** (prompt-injection resistant). Empty catalog → friendly empty state, never blank/crash.

---

## 7. Testing Strategy (pragmatic, solo, speed-first)

- **Unit (test-first per TDD):** weighted-overall + letter-band math; scorecard JSON decode/validation; session state machine transitions (`created→in_progress→completed→scoring→scored` / `failed` / `abandoned`); cache-projection logic.
- **Edge-function tests (Deno):** `score-session` parsing vs. golden + malformed Claude fixtures; webhook idempotency on duplicate `vendor_call_id`; RLS tests (user A cannot read user B's data).
- **Mocked integration:** fake voice-vendor + recorded-fixture Claude → full `start → webhook → score → scorecard` runs deterministically, zero API spend.
- **Manual smoke checklist (run before each TestFlight build):** real-device call — barge-in, latency, incoming-call interruption, airplane-mode reconnect, mic-denied path, force-quit-mid-call still yields a scored/abandoned session via webhook.
- **Out of scope for MVP:** load/perf testing, automated UI tests.

---

## 8. Success Criteria (Definition of Done for the MVP)

1. A new user can sign in with Apple, complete onboarding, and reach Home in < 1 minute.
2. From Home, a user can start a high-ticket-closing scenario and hold a natural, low-latency voice roleplay with an AI prospect, including barge-in.
3. Ending the call reliably produces a schema-valid scorecard (6 weighted dimensions, strengths/gaps, ≥2 "say-this-instead" moments, timestamped transcript) within ~30s typical.
4. History and progress persist across app reinstalls (server-backed) and render from cache offline (read-only).
5. Every error path in §6 degrades gracefully — no orphaned sessions, no lost paid calls, no garbage scorecards, no crashes.
6. All §7 unit/edge/integration tests pass; the manual smoke checklist passes on a real device.
7. No API keys present in the app binary; RLS verified to prevent cross-user data access.

---

## 9. Open Decisions & Risks (resolve during planning)

1. **Voice vendor selection (Vapi vs. Retell vs. LiveKit Agents).** Decision criteria: (a) supports Anthropic/Claude as the in-call LLM (custom-LLM hookup), (b) emits a reliable end-of-call webhook with full timestamped transcript, (c) supports ElevenLabs voices, (d) per-minute cost, (e) telephony support (eases Phase 4). **Risk:** some platforms are GPT-oriented. Mitigation/fallback: if a vendor cannot use Claude in-call, use the vendor's supported LLM for the in-call prospect and keep **Claude for scoring** (`score-session`); revisit in-call model later. To be settled at plan time with a short spike.
2. **Voice cost guardrails.** Per-minute realtime cost is the main running cost of a free MVP. Mitigation: soft session-length nudge, a hard safety cap (e.g. ~15 min) to bound spend, and abandon-without-scoring for too-short calls. Confirm exact caps at plan time.
3. **Claude model pinning.** Use the latest capable Claude model at build time; pin via `model_version` so scorecard reproducibility survives model upgrades. Migration of the rubric across model versions is a later concern.
4. **Persona prompt quality** is the single biggest driver of perceived realism — treat the seed `system_prompt` content as a first-class deliverable in the plan, not an afterthought.

---

*End of design spec. On approval, proceed to the `writing-plans` skill to produce the implementation plan.*
