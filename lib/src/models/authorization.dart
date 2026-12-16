import 'health_data_type.dart';
import 'health_error.dart';

/// The authorization state for one data type.
enum AuthorizationStatus {
  notDetermined,
  denied,
  authorized,

  /// The platform will not say. On iOS, HealthKit deliberately hides whether
  /// *read* access was granted (to protect privacy), so read-only types report
  /// `unknown` after the prompt. Treat it as "try the query; an empty result
  /// may mean no data or no permission".
  unknown,

  /// This platform has no such data type (for example
  /// `heartRateVariabilitySDNN` on Android, `heartRateVariabilityRMSSD` on
  /// iOS). [isAuthorized] is `false`; not counted in
  /// [AuthorizationResult.denied].
  unsupported;

  bool get isAuthorized => this == authorized;

  static AuthorizationStatus fromName(String? name) =>
      AuthorizationStatus.values.firstWhere((s) => s.name == name,
          orElse: () => AuthorizationStatus.unknown);
}

/// Whether calling `requestAuthorization` with the same arguments would show
/// the user a permission screen. Use it to decide whether to show your own
/// explanation first, or to skip a request that would change nothing.
enum AuthorizationRequestStatus {
  /// Asking would show a permission screen.
  ///
  /// - iOS: at least one type has never been asked for (HealthKit's
  ///   `shouldRequest`).
  /// - Android: at least one permission is not granted. Health Connect may
  ///   still decline to show its screen after the user has refused several
  ///   times; then `requestAuthorization` returns the denied statuses.
  shouldRequest,

  /// Nothing new to ask: on iOS every type has been asked for already
  /// (granted or not: iOS never asks twice), on Android every permission is
  /// granted.
  unnecessary,

  /// The platform could not tell.
  unknown;

  static AuthorizationRequestStatus fromName(String? name) =>
      AuthorizationRequestStatus.values.firstWhere((s) => s.name == name,
          orElse: () => AuthorizationRequestStatus.unknown);
}

/// Result of a permission request.
class AuthorizationResult {
  const AuthorizationResult(this.statuses, {this.history, this.background});

  final Map<HealthDataType, AuthorizationStatus> statuses;

  /// State of the history permission (data older than 30 days on Android),
  /// or `null` when it wasn't requested (`includeHistory: false`).
  ///
  /// - Android: [AuthorizationStatus.authorized] or
  ///   [AuthorizationStatus.denied]; [AuthorizationStatus.unsupported] when
  ///   the device's Health Connect has no history feature.
  /// - iOS: always [AuthorizationStatus.authorized]: HealthKit has no
  ///   history limit.
  ///
  /// Not part of [allGranted], [denied] or [anyDenied]: without it, recent
  /// data still works.
  final AuthorizationStatus? history;

  /// State of the background-read permission (Health Connect's
  /// `READ_HEALTH_DATA_IN_BACKGROUND`), or `null` when it wasn't requested
  /// (`includeBackground: false`).
  ///
  /// - Android: [AuthorizationStatus.authorized] or
  ///   [AuthorizationStatus.denied]; [AuthorizationStatus.unsupported] when
  ///   the device's Health Connect has no background-read feature. Without
  ///   it, reads from a background worker fail with [AuthorizationDenied].
  /// - iOS: always [AuthorizationStatus.authorized]: HealthKit reads work in
  ///   the background (but not while the device is locked).
  ///
  /// Not part of [allGranted], [denied] or [anyDenied]: without it,
  /// foreground reads still work.
  final AuthorizationStatus? background;

  AuthorizationStatus statusFor(HealthDataType type) =>
      statuses[type] ?? AuthorizationStatus.notDetermined;

  /// All supported types definitely granted. Types the platform doesn't have
  /// ([AuthorizationStatus.unsupported]) are ignored. Always `false` on iOS
  /// for read-only types (see [AuthorizationStatus.unknown]); prefer
  /// [anyDenied] there.
  bool get allGranted => statuses.values
      .where((s) => s != AuthorizationStatus.unsupported)
      .every((s) => s.isAuthorized);

  /// Types this platform doesn't have.
  List<HealthDataType> get unsupported => [
        for (final e in statuses.entries)
          if (e.value == AuthorizationStatus.unsupported) e.key,
      ];

  List<HealthDataType> get denied => [
        for (final e in statuses.entries)
          if (e.value == AuthorizationStatus.denied) e.key,
      ];

  bool get anyDenied => denied.isNotEmpty;
}
