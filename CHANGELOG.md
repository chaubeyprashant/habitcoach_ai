# Changelog

## 2.0.0 — August 2026

HabitCoach AI is now **Taper**. The app has been rebuilt around a single
purpose: lowering your daily screen time gradually, from wherever you
actually are.

Version code `1787938270`. Same package (`io.habitcoach.ai`), so this is an
in-place update rather than a new listing.

### Added

- **Automatic screen time tracking (Android).** A native `UsageStatsManager`
  bridge reads real per-app foreground time. Foreground time is derived from
  the raw event stream (`ACTIVITY_RESUMED`/`ACTIVITY_PAUSED` pairs) rather
  than `queryUsageStats`, whose aggregated daily buckets over-report — they
  keep counting while an activity sits paused behind a dialog or with the
  screen off.
- **The taper.** A daily target that starts at your measured baseline and
  steps down 5/10/15% per week (Gentle/Steady/Fast), floored at a goal you
  set.
- **Weeks hold instead of punishing.** The target only drops on weeks you
  came in under it on at least 4 of 7 days. A bad week repeats the same
  target rather than piling on a harder one — the plan waits for you.
- **Instant baseline.** On first grant the app backfills roughly a week of
  usage from Android's event history, so you get a real baseline on day one
  instead of after seven days of measuring.
- **Per-app breakdown** with real launcher icons, plus a one-line observation
  about where the time actually went.
- **Verified phone-free sessions.** Unlike a plain timer, a finished session
  is checked against real usage data for the window it covered, so
  "phone-free" is a measurement rather than a promise.
- **Trends** — 7/30/90-day chart, this week versus last week, and cumulative
  time saved against your baseline.
- **Manual fallback** for iOS and for anyone who declines usage access.
  Everything except automatic tracking works unchanged.

### Changed

- Renamed throughout: HabitCoach AI → Taper. New tagline, onboarding, and
  navigation (Today / Trends / Plan / You).
- XP, streaks and achievements are now earned only by ending a day under
  target, finishing a verified phone-free session, or earning a lower weekly
  target. Nothing rewards opening the app.
- Going over target resets your streak but never removes XP you already
  earned.
- The AI coach writes one short daily note about your numbers. Every AI call
  has a hand-written on-device fallback using the same data, so the app reads
  the same with no API key, no network, or a failed request.
- Privacy policy rewritten to disclose usage-data collection, as required for
  an app holding `PACKAGE_USAGE_STATS`.

### Removed

- Habits, journal, vision board, roadmap, timetable, task photo-verification,
  accountability check-ins, and AI chat. Existing data for these is no longer
  read.
- Permissions that only those features needed: `CAMERA`,
  `SCHEDULE_EXACT_ALARM`, and `USE_FULL_SCREEN_INTENT`. The latter two are
  re-injected by `flutter_local_notifications` and are stripped explicitly
  via `tools:node="remove"`; both are Play-restricted and would otherwise
  need written justification.
- Unused dependencies: `image_picker`, `table_calendar`.

### Privacy

Your per-app breakdown — which apps you open and for how long — **never
leaves the device**. Cloud backup covers your plan, daily totals, profile and
sessions only; `FirestoreService.saveScreenTime` strips the per-app data
before upload.

### Known gaps

- Automatic tracking is Android-only. `UsageStatsManager` is the only public
  per-app usage API on mobile; iOS keeps Screen Time behind the
  FamilyControls entitlement.
- Sign-in is still required before first use, which is a significant first-run
  drop-off for a utility like this.
- The hosted privacy policy at `kPrivacyPolicyUrl` still describes the
  pre-pivot app and must be republished.
- The launcher icon is still the old rocket.
