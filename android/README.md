# FridgeCig for Android

Native Kotlin + Jetpack Compose port of the iOS app. Lives beside the Xcode
project so models, assets and docs stay in one repo.

## Build & run

```sh
cd android
./gradlew installDebug          # needs an emulator or device
./gradlew testDebugUnitTest     # logic tests (streaks, badges, validation, stats, volume)
```

`local.properties` (git-ignored) needs `sdk.dir`, plus for purchases:

```
revenueCatApiKey=goog_xxx   # RevenueCat → Project → Apps → Google Play app → Public SDK key
```

Without a key the app runs; the paywall says purchases aren't set up.
Release signing reads `keystore.properties` (git-ignored), same layout as ScriptureAI.

## What's in v1

| Area | Status |
|---|---|
| Onboarding (brand + usual drink) | ✅ |
| Log a drink: brand, container, special edition, America 250 state, custom size (oz/mL), rating, note, time, photo | ✅ |
| Validation (2-min rate limit, duplicate, ±time window, size bounds) | ✅ same rules as iOS |
| Today card, streaks, streak freezes (Pro, auto-used) | ✅ |
| All 89 badges, unlock celebration queue | ✅ rules ported 1:1 from `BadgeStore` |
| Stats (totals, last 7 days, time of day, favourite containers) | ✅ |
| History with edit/delete | ✅ |
| America 250 state can collection | ✅ grid (iOS has a map; see TODO) |
| Settings: brand, units, themes (Pro), streak reminder, delete data | ✅ |
| Paywall (RevenueCat, `pro` entitlement shared with iOS) | ✅ needs Play products + key |
| Home-screen widget (Glance) with one-tap log | ✅ |
| Backup: Room DB, DataStore, photos via Android Auto Backup | ✅ |
| Social (friends, leaderboards, feed) | 🚧 placeholder screen until Supabase lands |

## Layout

```
app/src/main/java/co/brevinb/fridgecig/
  model/          Pure Kotlin ports of the iOS models. Enum `raw` values match iOS strings.
  logic/          Streaks, BadgeEngine, EntryValidator, DrinkStats. No Android deps; unit-tested.
  data/           Room (drink history), DataStore (settings, badges, state cans), photos, DrinkRepository.
  purchases/      RevenueCat wrapper.
  notifications/  Evening streak reminder (one-shot alarm, re-planned after every change).
  widget/         Glance "Today" widget + quick-add action.
  ui/             Compose screens, one package per tab.
res/drawable/ic_*.xml   Generated from the iOS asset-catalog SVGs (stroke icons, tinted at runtime).
```

## Differences from iOS worth knowing

- **No Watch / Siri / HealthKit.** Wear OS, App Actions and Health Connect would be the equivalents.
- **No photo "is this a can?" check.** iOS uses Vision; Android would need ML Kit image labelling or a
  server check before photos go public. Photos are private on-device today, so nothing is exposed.
- **State cans** use a grid rather than the iOS US map.
- **Widget feedback**: if a quick add is rate-limited the widget shows a toast, which Android only
  displays if notifications are allowed for the app.
- Purchases are per-store: an iOS Pro subscriber isn't Pro on Android until accounts are linked.

## TODO before Play Store

1. Create the Play Console app (`co.brevinb.fridgecig`), subscriptions matching iOS, and attach them
   to the RevenueCat `pro` entitlement + current offering. Put the `goog_` key in `local.properties`.
2. Upload key + `keystore.properties`; `./gradlew bundleRelease`.
3. ~~Store listing screenshots~~ done: `screenshots-android/final/` (5 phone shots, feature graphic, 512 icon).
   Rebuild with `.venv-aso/bin/python .aso-tools/android_compose.py`; recapture from a debug build after
   `adb shell am broadcast -a co.brevinb.fridgecig.debug.SEED_SCREENSHOTS -p co.brevinb.fridgecig`.
4. Analytics: `Telemetry.kt` sends the same TelemetryDeck events as iOS (debug builds send test
   signals). Keep the privacy policy and Play's Data safety form in step with it.
5. Social: see `docs/android/supabase-plan.md`.
