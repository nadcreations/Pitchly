# Pitchly Backend

Hosted Supabase + Deno edge functions for the MVP core practice loop.
All AI/vendor keys live server-side; pure logic is interface-isolated and
unit-tested with zero API spend.

## Environment

Two distinct groups (see `.env.example`):

- **Function runtime** — read by the deployed functions / `supabase functions serve`:
  `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `PUBLIC_FUNCTIONS_BASE_URL`,
  `ANTHROPIC_API_KEY`, `CLAUDE_MODEL` (optional, defaults `claude-opus-4-7`),
  `VAPI_API_KEY`, `VENDOR_WEBHOOK_SECRET` (shared secret for the
  Vapi → `voice-webhook` call and the `voice-webhook` → `score-session` hop).
- **Supabase CLI + DB-backed tests** — `SUPABASE_PROJECT_REF`,
  `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, and `SB_URL`, `SB_ANON_KEY`,
  `SB_SERVICE_ROLE_KEY` (read by `rls_test.ts` / `supabase_db_test.ts`).

Copy `.env.example` → `.env` (git-ignored) and fill it in.

## Setup (hosted Supabase — no Docker)
1. Create a free project at supabase.com.
2. Fill `supabase/.env` from `.env.example`.
3. `supabase link --project-ref "$SUPABASE_PROJECT_REF" --password "$SUPABASE_DB_PASSWORD"`
4. `supabase db push` — applies migrations (0001 schema, 0002 RLS, 0003 seed).

Never run `supabase db reset` or `supabase start` against the hosted project.

## Test
Run from the `supabase/` directory.

Pure suites (no project, no `.env`, no API spend — the bulk of the tests):
```
deno test --allow-env --allow-read tests/
```
DB-backed suites (`rls_test.ts`, `supabase_db_test.ts`) additionally need the hosted env:
```
set -a; source .env; set +a
export SB_URL SB_ANON_KEY SB_SERVICE_ROLE_KEY
deno test --allow-env --allow-net --allow-read tests/
```

## Deploy
```
supabase functions deploy start-session voice-webhook score-session
```
Set the function-runtime env vars in the Supabase dashboard. Point the Vapi
assistant `server.url` at `https://<ref>.functions.supabase.co/voice-webhook`
and send header `x-vendor-secret: $VENDOR_WEBHOOK_SECRET`. `score-session`
requires the same `x-vendor-secret` header.

## Architecture
`functions/_shared/` (`rubric`, `scorecard_schema`, `scoring`, `claude`,
`vendor`, `supabase_db`, `ports`, `types`, `constants`) is pure,
interface-isolated logic, unit-tested with fakes. Each edge function
`index.ts` is a thin HTTP adapter whose `Deno.serve` wiring is guarded by
`if (import.meta.main)` so tests import the pure handler without starting a
server. The voice vendor's end-of-call webhook is the authority for "call
ended"; scoring is idempotent and re-runnable.
