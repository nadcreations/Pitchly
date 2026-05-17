# Pitchly iOS 2a — Manual Smoke Checklist (run before any TestFlight)

Automated sanity already verified: app **builds** for generic iOS *and* the
iPhone 17 Pro simulator (iOS 26.2), and **launches without crashing** on the
Fake-gateway path; `PitchlyCore` unit suite = **32/32 green**.

Run the manual passes below on an iPhone 17 Pro simulator (Fake gateway, no
creds) AND — once `Secrets.xcconfig` has real hosted values and Sign in with
Apple is provisioned on a real Apple Developer team — on a real device.

## Fake gateway (simulator, no creds)
- [ ] App launches to the Sign-in screen (no crash). *(automated: launches OK)*
- [ ] Tapping Sign in with Apple: the fake path signs in; app routes to
      Onboarding (no profile yet).
- [ ] Onboarding: pick a role + a deal-value range (and once with "Skip");
      Continue routes to the 3-tab shell.
- [ ] Practice tab: empty state renders cleanly (Fake has no seeds) — no
      crash; pull-to-refresh works.
- [ ] Progress tab: empty state renders; no crash.
- [ ] Profile tab: Sign out returns to the Sign-in screen.

## Real hosted gateway (device; Secrets.xcconfig filled; backend Plan 1 deployed)
- [ ] Sign in with Apple completes; first run → Onboarding; profile persists
      (relaunch → straight to the tabs).
- [ ] Practice tab lists seeded high-ticket-closing scenarios grouped by stage,
      sorted within a stage; Scenario detail opens.
- [ ] Progress tab shows real history + progress summary; tapping a scored
      session opens its Scorecard (dimensions / strengths / gaps / "say this
      instead").
- [ ] Offline: relaunch in airplane mode → cached scenarios still render
      (read-only); network-dependent actions degrade gracefully.
- [ ] No API keys in the built app (only the anon key + URLs);
      `Secrets.xcconfig` is git-ignored and not committed.

## Deferred / out of scope (Plan 2b or your-device follow-up)
- Real-secrets wiring (Info.plist `$(SUPABASE_URL)` keys + `Secrets.xcconfig`
  as the build config): until set, the app uses `FakeSupabaseGateway` and runs
  offline-safe. Set these in Xcode once you have the hosted project + Apple
  Developer team.
- Live voice roleplay ("Start Practice") is **Plan 2b** — the button is
  intentionally disabled in `ScenarioDetailView`.
