# Taper

**Cut your screen time, one week at a time.**

Most people reach for their phone 5+ hours a day. Going cold turkey never
sticks. Taper measures what you actually do, then lowers the bar by a few
percent every week — and only on weeks you held the line.

## How it works

1. **Measure.** With Android's Usage access permission, Taper reads real
   per-app foreground time. It also backfills the last ~7 days on first run,
   so you get a true baseline immediately instead of waiting a week.
2. **Taper.** Your daily target starts at your measured baseline and steps
   down 5/10/15% per week depending on the pace you choose, floored at the
   goal you set.
3. **Hold, don't punish.** The target only drops on weeks you came in under
   it on at least 4 of 7 days. A bad week repeats the same target rather than
   piling on a harder one.

## Running it

```bash
flutter pub get
flutter run
```

```bash
flutter test
```

## Platform support

Automatic tracking is **Android only**. `UsageStatsManager` is the only public
per-app usage API on any mobile platform; iOS keeps Screen Time behind the
FamilyControls entitlement, which a normal app cannot read. On iOS the app
falls back to manual daily entry and everything else works unchanged.

## Architecture

```
lib/
├── main.dart / app.dart      # Entry point, Hive/Firebase/notification init
├── core/                     # Constants, router, theme, extensions, utils
├── models/
│   ├── screen_time.dart      # AppUsage, DayUsage, TaperPlan, WeeklyReview
│   ├── session.dart          # PhoneFreeSession, OfflineActivity
│   ├── user_profile.dart     # Reason for cutting back, coach tone, XP
│   └── coach.dart            # CoachNote
├── services/
│   ├── screen_time/
│   │   ├── usage_stats_service.dart   # Platform channel to Android
│   │   └── taper_service.dart         # Pure taper maths — fully unit tested
│   ├── ai/                   # Coach wording, with on-device fallbacks
│   ├── gamification/         # XP/streaks, all tied to being off the phone
│   ├── notifications/        # Target nudges + evening recap
│   ├── firebase/             # Auth-backed cloud backup
│   └── storage/              # Hive, the source of truth
├── repositories/             # ScreenTimeRepository, User, Session
├── providers/                # Riverpod
└── features/
    ├── onboarding/           # Pitch → permission → your real number → plan
    ├── today/                # Today's usage vs target, coach note, top apps
    ├── trends/               # 7/30/90-day chart, this week vs last
    ├── plan/                 # The taper: baseline → now → goal
    ├── apps/                 # Full per-app breakdown
    ├── session/              # Verified phone-free stretches
    ├── profile/ settings/    # XP, achievements, nudges, tone, privacy
    └── auth/ splash/ privacy/ feedback/
```

### The native bridge

`android/app/src/main/kotlin/io/habitcoach/ai/UsageStatsBridge.kt` derives
foreground time from `UsageStatsManager.queryEvents` (pairing
`ACTIVITY_RESUMED`/`ACTIVITY_PAUSED`) rather than `queryUsageStats`, whose
aggregated daily buckets over-report — they keep counting while an activity
sits paused behind a dialog or with the screen off.

`PACKAGE_USAGE_STATS` is a *special* permission: it is not granted by a
runtime dialog. The user must flip a switch in Settings > Usage access, so the
app re-checks the permission on resume rather than awaiting a callback.

## Privacy

Which apps you use, and for how long, **never leaves the device**. Cloud
backup covers your plan, daily totals, and profile only — the per-app
breakdown is explicitly stripped before upload
(`FirestoreService.saveScreenTime`).

## Before shipping

- The hosted privacy policy at `kPrivacyPolicyUrl` still describes the
  pre-pivot app and must be republished to match the in-app text.
- Play Console listing, screenshots, and app title still say "HabitCoach AI".
- The launcher icon (`assets/images/app_icon.png`) is still the old rocket.
