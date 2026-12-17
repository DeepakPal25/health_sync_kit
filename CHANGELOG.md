# Changelog

## 0.4.1 - 2026-12-17

- Package metadata only: the pub.dev description now lists the data types covered (steps, sleep, heart rate, HRV, workouts, weight), and the `analytics` topic is replaced by `wearable`. No API or behavior changes.

## 0.4.0 - 2026-12-16

- **Should-request status.** New `authorizationRequestStatus(read, {write, includeHistory, includeBackground})` on `HealthSyncClient` and `HealthSource` returns `AuthorizationRequestStatus.shouldRequest`, `unnecessary` or `unknown`: whether `requestAuthorization()` with the same arguments would prompt. iOS uses HealthKit's `getRequestStatusForAuthorization` (`unnecessary` once every type has been asked for, granted or not). Android compares the permissions the request would ask for with those already granted. Unsupported types are ignored, an empty request is `unnecessary`, and it throws `HealthDataNotAvailable` without a health store.
- Android: `requestAuthorization` and `authorizationRequestStatus` build their permission set in one place, so the two always agree.
- `MockHealthSource` reports `shouldRequest` until each supported type (and history / background, where supported) has been requested.
- **Breaking for custom `HealthSource` implementations:** add `authorizationRequestStatus()`.

## 0.3.0 - 2026-12-16

- **Paged and limited reads.** `HealthSyncClient.quantityPages()` streams raw samples one page at a time, oldest or newest first, and only reads the next page when it is consumed. `newest(type, count:)` returns the N most recent samples and `latest(type)` the most recent one (for example the current weight); both read only as many pages as needed and look back `defaultLookback` (five years) unless given a range. `excludeManualEntries` applies per page.
- New `HealthSource.quantityPage()` and `QuantityPage` (`samples`, `nextPageToken`, `hasMore`). Android uses Health Connect page tokens (`pageSize` counts records, so heart-rate series can yield more samples). iOS pages with a start-date cursor, so samples sharing a start date are neither skipped nor repeated. `MockHealthSource` pages by offset.
- **Structured error codes.** Every `HealthError` has a `code` (`HealthErrorCode`) and `isRetryable` (true for `rateLimitExceeded`, `deviceLocked`, `unavailable` and `authorizationInProgress`). `QueryFailed` gains `code` (`unknown` by default; part of equality).
- New errors `RateLimitExceeded` (Health Connect quota; detected from the exception message) and `DeviceLocked` (iOS `errorDatabaseInaccessible`). Android also reports `TransactionTooLargeException` as `dataTooLarge`, `RemoteException` / `IOException` as `unavailable` and `IllegalArgumentException` as `invalidArgument`. iOS maps `errorHealthDataUnavailable` / `errorHealthDataRestricted` to `HealthDataNotAvailable` (reason `unsupported` / `restricted`) and `errorInvalidArgument` to `invalidArgument`.
- `unsupported` errors without a type are now `QueryFailed(code: notSupported)`.
- **Background reads (Android).** `requestAuthorization(..., includeBackground: true)` also requests `READ_HEALTH_DATA_IN_BACKGROUND` when the device's Health Connect supports it; declare it in your manifest. The outcome is `AuthorizationResult.background` (`null` when not requested; `unsupported` without the feature; always `authorized` on iOS) and is not counted in `allGranted` / `denied` / `anyDenied`. New `backgroundAuthorizationStatus()`.
- **Feature checks.** New `HealthFeature` enum and `isFeatureAvailable(feature)` on `HealthSyncClient` and `HealthSource`. Android asks Health Connect's feature API (`false` when Health Connect is unavailable); iOS reports history, background and mindfulness as available, skin temperature on iOS 16+, and planned exercise / personal health records as unavailable.
- `MockHealthSource`: new `features` set simulates missing Health Connect features; `historySupported` and the new `backgroundSupported` are shortcuts over it.
- **Breaking:** exhaustive `switch`es over `HealthError` need cases for `RateLimitExceeded` and `DeviceLocked`. Custom `HealthSource` implementations must add `quantityPage()`, `backgroundAuthorizationStatus()` and `isFeatureAvailable()`, and `requestAuthorization` gains `includeBackground`.

## 0.2.0 - 2026-12-03

- **Health Connect history permission.** `requestAuthorization(..., includeHistory: true)` also requests `READ_HEALTH_DATA_HISTORY` (data older than 30 days) when the device's Health Connect supports it; declare it in your manifest. The outcome is `AuthorizationResult.history` (`null` when not requested; `unsupported` on Health Connect without the feature; always `authorized` on iOS) and is not counted in `allGranted` / `denied` / `anyDenied`. New `historyAuthorizationStatus()`.
- **Manual-entry flags.** `QuantitySample`, `SleepSample` and `Workout` gain `recordingMethod` (`RecordingMethod.automatic` / `active` / `manual` / `unknown`) and `isManualEntry`. Android maps Health Connect's `Metadata.recordingMethod` (sleep stages take their session's); iOS reports `manual` for `HKMetadataKeyWasUserEntered`, otherwise `unknown`.
- **`HealthSyncClient(excludeManualEntries: true)`** drops manual entries from raw samples, sleep, workouts, `statistics()`, `daily()` and the analytics built on them. `statistics()` / `daily()` take `excludeManual:` to override per call. When manual entries are present in a range, the aggregate is computed from the remaining raw samples (`deduplicated: false`). `changes()` is never filtered.
- iOS: `writeQuantity()` now sets `HKMetadataKeyWasUserEntered`, matching Android's manual recording method.
- `MockHealthSource`: `addQuantity` / `addSleep` / `addWorkout` take `recordingMethod:`; `writeQuantity` marks samples manual; `historySupported` simulates Health Connect without the history feature.
- **Breaking for custom `HealthSource` implementations:** `requestAuthorization` gains `includeHistory`, and `historyAuthorizationStatus()` is new. Apps that only use `HealthSyncClient` / `LiveHealthSource` / `MockHealthSource` are unaffected.
- Example: Android Gradle Plugin 9.1.1 (required by Flutter 3.50+).

## 0.1.2 - 2026-11-19

- CI: cache Gradle dependencies and retry the Android example build on transient Maven Central rate limits (HTTP 429). No changes to the package API or behavior.

## 0.1.1 - 2026-11-18

- Shorter package description, within pub.dev's 180-character limit.
- Example: the iOS write usage string (`NSHealthUpdateUsageDescription`) no longer claims the app saves water; the example only reads health data.

## 0.1.0 - 2026-11-18

Initial release: a Flutter port of [HealthSyncKit](https://github.com/DeepakPal25/HealthSyncKit).

- `HealthSyncClient` over HealthKit (iOS) and Health Connect (Android), with 35 data types in canonical units.
- `HealthSource` seam, `LiveHealthSource`, and `MockHealthSource` with seeded `SyntheticHealthData`. `MockHealthSource.supported` limits the supported types; `MockHealthSource.pageSize` makes `changes()` paginate so change-feed handling can be tested.
- De-duplicated `statistics()` / `daily()` with raw-sample fallback. `StatisticsResult.isDerived` / `DailyValue.isDerived` mark values that were computed rather than read directly.
- Authorization: `requestAuthorization`, `authorizationStatus()` and `supportedTypes()`. Types the platform lacks are reported as `AuthorizationStatus.unsupported`, are not counted as denied, and are ignored by `AuthorizationResult.allGranted`. Concurrent `requestAuthorization` calls are queued and run one at a time.
- Typed errors (`sealed class HealthError`), including `AuthorizationInProgress` and `HealthDataNotAvailable(reason: 'pluginNotRegistered')` when no native plugin is registered.
- Workouts with calories, distance and heart-rate totals. `Workout.totalsAttribution` (`sameApp`, `allApps`, `none`) says where the totals came from.
- Sleep: night grouping across midnight, per-night source selection, `inBed` handling, naps, score, efficiency, circular consistency, sleep debt, social jetlag. `SleepNight.summary` is computed once and cached.
- Activity: score with configurable goals, today-aware streaks, longest streak, training load (ACWR).
- Recovery: readiness from HRV and resting-HR baselines plus sleep.
- Statistics: percentile, EMA, sample SD, time-based trend, baselines, anomaly detection.
- Incremental sync (`changes()`) and `writeQuantity()`.
- Fixes for HealthSyncKit issues; see doc/GAP_ANALYSIS.md.
- `PRIVACY.md` privacy policy template and a README "Publishing your app" section (App Store HealthKit review, Google Play Health Connect declaration).

### Android

- Builds with AGP 8.11.1, Kotlin 2.2.20, compileSdk 36 and Java 17. Apps need `compileSdk = 36`, AGP ≥ 8.9.1 and minSdk 26.
- Dependencies: `androidx.health.connect:connect-client` 1.1.0, `androidx.activity:activity-ktx` 1.13.0, `kotlinx-coroutines-android` 1.11.0.
- Android 14+ permission requests use `ActivityCompat.requestPermissions`; Android 13 and below launch the Health Connect permission screen.
- When no app writes active calories, `activeEnergyBurned` sums fall back to total calories − basal metabolic rate (clamped at 0) and are marked `isDerived`. `requestAuthorization` asks for `READ_TOTAL_CALORIES_BURNED` and `READ_BASAL_METABOLIC_RATE` whenever `activeEnergyBurned` is requested; add them to your manifest.
- Health Connect queries and conversion run off the main thread.

### iOS

- Deployment target iOS 13.
