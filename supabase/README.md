# Pitchly Backend

Hosted Supabase + Deno edge functions for the MVP core practice loop.

## Setup (hosted Supabase — no Docker)
1. Create a free project at supabase.com.
2. Fill `supabase/.env` (git-ignored; see `.env.example`): `SB_URL`, `SB_ANON_KEY`, `SB_SERVICE_ROLE_KEY`, `SUPABASE_PROJECT_REF`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`, `VENDOR_WEBHOOK_SECRET` (plus `ANTHROPIC_API_KEY` / `VAPI_API_KEY` for real, non-test runs).
3. `supabase link --project-ref "$SUPABASE_PROJECT_REF" --password "$SUPABASE_DB_PASSWORD"`
4. `supabase db push`  — applies migrations (0001 schema, 0002 RLS, 0003 seed).

Never run `supabase db reset` or `supabase start` against the hosted project.

## Test
From the `supabase/` directory:
```
deno test --allow-env --allow-read tests/        # pure handler/logic suites (no DB, no API spend)
```
The DB-backed suites additionally need the hosted env:
```
set -a; source .env; set +a
export SB_URL SB_SERVICE_ROLE_KEY SB_ANON_KEY
deno test --allow-env --allow-net --allow-read tests/
```

## Deploy
```
supabase functions deploy start-session voice-webhook score-session
```
Set the same env vars in the Supabase dashboard. Point the Vapi assistant `server.url` at
`https://<ref>.functions.supabase.co/voice-webhook` (send header `x-vendor-secret: $VENDOR_WEBHOOK_SECRET`).
`score-session` requires the same `x-vendor-secret` header.

## Architecture
Pure logic (`functions/_shared/`: `rubric`, `scorecard_schema`, `scoring`, `claude`, `vendor`, `supabase_db`) is interface-isolated and unit-tested with zero API spend. Edge functions are thin HTTP adapters whose `Deno.serve` wiring is guarded by `if (import.meta.main)` so tests import the pure handler without starting a server. The voice vendor's end-of-call webhook is the authority for "call ended"; scoring is idempotent and re-runnable.
