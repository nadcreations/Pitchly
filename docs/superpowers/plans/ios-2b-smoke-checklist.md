# Pitchly — Live Voice Manual Smoke Checklist

Manual end-to-end verification for the core practice loop. Automated tests
(`PitchlyCore swift test`, `xcodebuild build`) cover logic and compilation; the
items below cover what only a human on a device/simulator can confirm: the live
voice call (Vapi), audio, navigation, and the scoring round-trip.

Run this before any release and after any change to live-session, scoring-wait,
or gateway code.

## A. Fake mode (no backend credentials — default offline build)

This is the path when `SUPABASE_URL` / `SUPABASE_ANON_KEY` / `FUNCTIONS_BASE_URL`
are absent or contain `REPLACE`. The app must be fully usable offline.

- [ ] App launches without crashing on iPhone 17 Pro simulator (iOS 26.x).
- [ ] Onboarding appears on first launch; selecting a niche + deal-value range
      advances to the catalog.
- [ ] Catalog lists high-ticket-closing scenarios grouped by stage.
- [ ] Tapping a scenario opens its detail screen with a "Start Practice" button.
- [ ] Tapping "Start Practice" pushes the live session screen.
- [ ] Live session shows "Connecting…", then a running MM:SS timer ("Listening…").
- [ ] After the soft target, the "You can wrap up when ready" hint appears.
- [ ] "End Call" transitions to "Analyzing your call…".
- [ ] Scoring resolves to a scorecard (fake gateway returns a scored session):
      grade letter, strengths, and "better lines" all render.
- [ ] Returning to the catalog and re-entering a scenario works (no stale state).
- [ ] History/Progress reflects the completed session.

## B. Live mode (real backend + Vapi credentials)

Requires `Pitchly/Secrets.xcconfig` (gitignored) populated with a real
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `FUNCTIONS_BASE_URL`, and a Supabase
project whose `start-session` edge function returns a valid Vapi client token.
Run on a physical device (microphone required).

- [ ] Sign in with Apple completes and persists across relaunch.
- [ ] "Start Practice" obtains a session + client token from `start-session`
      (no "Connecting…" hang; failures show the failure screen, not a spinner).
- [ ] First "Start Practice" prompts for microphone access (the app
      pre-flights mic permission). If denied, a failure screen with written
      Settings guidance appears — the app does NOT crash.
- [ ] The Vapi call connects: you hear the AI buyer persona speak.
- [ ] Speaking is picked up; the persona responds; you can interrupt it.
- [ ] "End Call" ends the Vapi call cleanly (no audio bleed, no crash).
- [ ] Scoring polls and resolves: scorecard reflects the actual conversation.
- [ ] A call ended in < the minimum duration shows the "too short to score"
      state, not a scorecard.
- [ ] Backgrounding the app mid-call and returning does not crash.

## C. Known limitations (not bugs)

- Scoring completion uses polling (every 2s, 120s cap). A very slow scoring run
  surfaces the "still scoring — check Progress shortly" state; the scorecard
  appears in Progress once ready. Realtime push is a future enhancement.
- Fake mode always returns a deterministic scored session; it does not exercise
  Vapi audio or Claude scoring.
- Live mode requires a physical device; the simulator has no usable microphone
  for the Vapi call.
- Orphaned `created`/`in_progress` sessions from a pre-call failure (e.g. the
  call never started after `start-session` created the row) are reclaimed by
  the backend reaper, not the client. No Vapi webhook fires when the call never
  started, so the client only best-effort tears down locally.
- A full in-app mic-permission block-screen with a one-tap "Open Settings" deep
  link is a follow-up. Denied permission currently surfaces as a failure screen
  with written Settings guidance ("Settings › Pitchly"), not a crash.

## D. Regression gate (automated — must pass before this checklist)

- [ ] `cd PitchlyCore && swift test` → all tests pass.
- [ ] `xcodebuild -project Pitchly.xcodeproj -scheme Pitchly -destination 'generic/platform=iOS' build` → `** BUILD SUCCEEDED **`.
- [ ] `xcodebuild ... -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build` succeeds and the app launches crash-free in that simulator.
