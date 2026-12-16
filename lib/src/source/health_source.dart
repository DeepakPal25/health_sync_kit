import '../models/authorization.dart';
import '../models/date_range.dart';
import '../models/health_data_type.dart';
import '../models/samples.dart';
import '../models/statistics.dart';

/// Whether the platform health store can be used.
enum HealthAvailability {
  available,

  /// Android: Health Connect isn't installed (Android 13 and below).
  notInstalled,

  /// Android: Health Connect must be updated.
  updateRequired,

  /// No health store on this device (iPad, old Android, emulator without HC).
  unsupported;

  bool get isAvailable => this == available;

  static HealthAvailability fromName(String? name) =>
      HealthAvailability.values.firstWhere((a) => a.name == name,
          orElse: () => HealthAvailability.unsupported);
}

/// Optional platform features whose availability depends on the device's
/// Health Connect version (Android). Check with
/// [HealthSource.isFeatureAvailable] before relying on one.
enum HealthFeature {
  /// Reading data older than 30 days (`READ_HEALTH_DATA_HISTORY`).
  readHistory,

  /// Reading while the app is in the background
  /// (`READ_HEALTH_DATA_IN_BACKGROUND`).
  readInBackground,

  /// Skin temperature records.
  skinTemperature,

  /// Planned exercise sessions (training plans).
  plannedExercise,

  /// Mindfulness sessions.
  mindfulnessSession,

  /// Personal health records (medical data).
  personalHealthRecords;

  static HealthFeature? fromName(String? name) {
    for (final f in values) {
      if (f.name == name) return f;
    }
    return null;
  }
}

/// The abstraction boundary over the platform health store.
///
/// `LiveHealthSource` talks to HealthKit (iOS) or Health Connect (Android)
/// through the native plugin; `MockHealthSource` serves in-memory data. All
/// analytics and `HealthSyncClient` are written against this interface, so
/// they run in unit tests and demos without a device.
abstract interface class HealthSource {
  Future<HealthAvailability> availability();

  /// The data types this platform can read at all (independent of
  /// permissions or whether the store is installed).
  Future<Set<HealthDataType>> supportedTypes();

  /// Requests read access to [read] and write access to [write].
  ///
  /// With [includeHistory], also asks for access to data older than 30 days
  /// (Health Connect's `READ_HEALTH_DATA_HISTORY`); the outcome is in
  /// [AuthorizationResult.history].
  ///
  /// With [includeBackground], also asks for permission to read while the
  /// app is in the background (Health Connect's
  /// `READ_HEALTH_DATA_IN_BACKGROUND`); the outcome is in
  /// [AuthorizationResult.background].
  Future<AuthorizationResult> requestAuthorization(
    Set<HealthDataType> read, {
    Set<HealthDataType> write = const {},
    bool includeHistory = false,
    bool includeBackground = false,
  });

  Future<AuthorizationStatus> authorizationStatus(HealthDataType type);

  /// Whether [requestAuthorization] with the same arguments would show the
  /// user a permission screen. iOS asks HealthKit; Android compares the
  /// permissions the request would ask for with those already granted.
  /// [includeHistory] and [includeBackground] need no prompt on iOS, and on
  /// Android count only where Health Connect has the feature.
  Future<AuthorizationRequestStatus> authorizationRequestStatus(
    Set<HealthDataType> read, {
    Set<HealthDataType> write = const {},
    bool includeHistory = false,
    bool includeBackground = false,
  });

  /// Whether data older than 30 days can be read: Android's history
  /// permission. [AuthorizationStatus.unsupported] when Health Connect on
  /// this device has no such feature; always
  /// [AuthorizationStatus.authorized] on iOS.
  Future<AuthorizationStatus> historyAuthorizationStatus();

  /// Whether data can be read while the app is in the background: Android's
  /// background-read permission. [AuthorizationStatus.unsupported] when
  /// Health Connect on this device has no such feature; always
  /// [AuthorizationStatus.authorized] on iOS.
  Future<AuthorizationStatus> backgroundAuthorizationStatus();

  /// Whether [feature] is available on this device. On Android this asks
  /// Health Connect (older versions lack newer features); `false` when the
  /// health store is unavailable. On iOS history, background reads and
  /// mindfulness are always available, skin temperature from iOS 16; planned
  /// exercise and personal health records report `false`.
  Future<bool> isFeatureAvailable(HealthFeature feature);

  /// Raw samples of a quantity [type], oldest first.
  Future<List<QuantitySample>> quantity(HealthDataType type, DateRange range);

  /// One page of raw samples of a quantity [type]: oldest first, or newest
  /// first with [newestFirst]. Pass the previous page's
  /// [QuantityPage.nextPageToken] as [pageToken] (with the same [type],
  /// [range] and [newestFirst]) to read the next page.
  ///
  /// [pageSize] (1–5,000) bounds the number of platform records per page.
  /// On Android a series record (heart rate) can hold many samples, so a
  /// page may contain more than [pageSize] samples there.
  Future<QuantityPage> quantityPage(
    HealthDataType type,
    DateRange range, {
    String? pageToken,
    int pageSize = QuantityPage.defaultSize,
    bool newestFirst = false,
  });

  Future<List<SleepSample>> sleep(DateRange range);

  Future<List<Workout>> workouts(DateRange range);

  /// One aggregate over [range], de-duplicated across sources by the
  /// platform. Returns `null` when the platform can't aggregate this type /
  /// option, in which case the client falls back to raw samples.
  ///
  /// Return a [StatisticsResult] with a `null` value when the platform can
  /// aggregate but there is no data.
  Future<StatisticsResult?> statistics(
      HealthDataType type, DateRange range, StatisticsOption option);

  /// Per-day aggregates over [range] (local calendar days), de-duplicated by
  /// the platform. Returns `null` when unsupported.
  Future<List<DailyValue>?> dailyStatistics(
      HealthDataType type, DateRange range, StatisticsOption option);

  /// Incremental sync: what changed for [type] since [anchor] (or everything
  /// from now on when [anchor] is `null`). Throws `SyncAnchorExpired` when the
  /// anchor is too old.
  Future<HealthChanges> changes(HealthDataType type, {String? anchor});

  /// Writes a quantity sample (requires write permission).
  Future<void> writeQuantity(
    HealthDataType type,
    double value, {
    required DateTime start,
    DateTime? end,
  });

  /// Opens the platform's health settings (Health Connect on Android, the
  /// Health app on iOS where possible).
  Future<void> openSettings();
}
