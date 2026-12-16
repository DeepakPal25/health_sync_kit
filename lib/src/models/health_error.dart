import 'health_data_type.dart';

/// A coarse, platform-neutral classification of a [HealthError], for code
/// that only needs to decide what to do next (retry, ask for permission,
/// give up) without matching every error class.
///
/// ```dart
/// try {
///   await health.steps(range);
/// } on HealthError catch (e) {
///   if (e.isRetryable) scheduleRetry();
/// }
/// ```
enum HealthErrorCode {
  /// No health store on this device, or it must be installed or updated.
  notAvailable,

  /// The user denied access.
  permissionDenied,

  /// The data type or operation isn't supported on this platform.
  notSupported,

  /// A bad argument, e.g. a date range with start after end.
  invalidArgument,

  /// Health Connect's read or write quota is used up. Retry later (quotas
  /// refill over about 15 minutes).
  rateLimitExceeded,

  /// iOS: the health database is encrypted while the device is locked.
  /// Retry once the device is unlocked.
  deviceLocked,

  /// The store's service is temporarily unreachable (Health Connect was
  /// updating or its process died). Retry shortly.
  unavailable,

  /// The request or a record is too big. Read in smaller pages.
  dataTooLarge,

  /// Another permission screen is showing.
  authorizationInProgress,

  /// An incremental-sync anchor expired.
  anchorExpired,

  /// Anything else.
  unknown;

  /// Whether the same call may succeed if retried later without changes.
  bool get isRetryable => switch (this) {
        rateLimitExceeded ||
        deviceLocked ||
        unavailable ||
        authorizationInProgress =>
          true,
        _ => false,
      };

  static HealthErrorCode fromName(String? name) => HealthErrorCode.values
      .firstWhere((c) => c.name == name, orElse: () => HealthErrorCode.unknown);
}

/// Errors surfaced by health_sync_kit. Sealed: `switch` over it is exhaustive.
///
/// For a coarser view, use [code] and [isRetryable].
sealed class HealthError implements Exception {
  const HealthError();

  /// The classification of this error.
  HealthErrorCode get code;

  /// Whether the same call may succeed if retried later; see
  /// [HealthErrorCode.isRetryable].
  bool get isRetryable => code.isRetryable;

  /// A user-facing explanation.
  String get message;

  /// What the user or developer can do about it, if anything.
  String? get recoverySuggestion => null;

  @override
  String toString() => '$runtimeType: $message';
}

/// No health store on this device (iPad without Health, Android without
/// Health Connect, emulator).
final class HealthDataNotAvailable extends HealthError {
  const HealthDataNotAvailable({this.reason});

  /// `notInstalled`, `updateRequired` or `unsupported` (Android),
  /// `restricted` (iOS, e.g. parental controls), or `pluginNotRegistered`
  /// when no native plugin answered the call.
  final String? reason;

  @override
  HealthErrorCode get code => HealthErrorCode.notAvailable;
  @override
  String get message => 'Health data is not available on this device'
      '${reason == null ? '' : ' ($reason)'}.';
  @override
  String? get recoverySuggestion => switch (reason) {
        'notInstalled' ||
        'updateRequired' =>
          'Install or update Health Connect from the Play Store '
              '(HealthSyncClient.openHealthSettings()).',
        'restricted' =>
          'Health data access is restricted on this device (e.g. by '
              'parental controls or a device-management profile).',
        'pluginNotRegistered' =>
          "Stop and rebuild the app (hot restart doesn't register new "
              'plugins); platform must be iOS or Android.',
        _ => 'HealthKit requires an iPhone or Apple Watch; Health Connect '
            'requires Android 9+.',
      };
  @override
  bool operator ==(Object other) =>
      other is HealthDataNotAvailable && other.reason == reason;
  @override
  int get hashCode => Object.hash(runtimeType, reason);
}

/// The user denied access.
final class AuthorizationDenied extends HealthError {
  const AuthorizationDenied([this.types = const []]);
  final List<HealthDataType> types;
  @override
  HealthErrorCode get code => HealthErrorCode.permissionDenied;
  @override
  String get message => 'Access to health data was denied.';
  @override
  String? get recoverySuggestion =>
      'Grant access in the Health app (iOS) or Health Connect (Android).';
  @override
  bool operator ==(Object other) => other is AuthorizationDenied;
  @override
  int get hashCode => (AuthorizationDenied).hashCode;
}

/// A query failed in the platform store.
///
/// [code] tells transient failures ([HealthErrorCode.unavailable]) apart
/// from bad requests ([HealthErrorCode.invalidArgument],
/// [HealthErrorCode.dataTooLarge]) and everything else
/// ([HealthErrorCode.unknown]).
final class QueryFailed extends HealthError {
  const QueryFailed(this.reason, {this.code = HealthErrorCode.unknown});
  final String reason;
  @override
  final HealthErrorCode code;
  @override
  String get message => 'Health query failed: $reason';
  @override
  String? get recoverySuggestion => switch (code) {
        HealthErrorCode.unavailable =>
          'The health service is busy or restarting; try again shortly.',
        HealthErrorCode.dataTooLarge =>
          'Read a shorter range, or use quantityPages() with a smaller '
              'pageSize.',
        _ => null,
      };
  @override
  bool operator ==(Object other) =>
      other is QueryFailed && other.reason == reason && other.code == code;
  @override
  int get hashCode => Object.hash(runtimeType, reason, code);
}

/// Health Connect refused the call because the app used up its API quota
/// (roughly 1,000–2,000 reads per 15 minutes, fewer in the background).
/// Retryable: the quota refills over time.
final class RateLimitExceeded extends HealthError {
  const RateLimitExceeded([this.reason]);

  /// The platform's message, if any.
  final String? reason;
  @override
  HealthErrorCode get code => HealthErrorCode.rateLimitExceeded;
  @override
  String get message => 'Too many health data requests; the rate limit was '
      'exceeded.';
  @override
  String? get recoverySuggestion =>
      'Wait a few minutes before retrying, and batch reads (daily '
      'statistics, paged reads) instead of many small queries.';
  @override
  bool operator ==(Object other) => other is RateLimitExceeded;
  @override
  int get hashCode => (RateLimitExceeded).hashCode;
}

/// iOS keeps the health database encrypted while the device is locked, so
/// reads fail (typically in background tasks). Retryable once unlocked.
final class DeviceLocked extends HealthError {
  const DeviceLocked();
  @override
  HealthErrorCode get code => HealthErrorCode.deviceLocked;
  @override
  String get message =>
      'Health data cannot be read while the device is locked.';
  @override
  String? get recoverySuggestion =>
      'Try again after the user unlocks the device (e.g. when the app '
      'returns to the foreground).';
  @override
  bool operator ==(Object other) => other is DeviceLocked;
  @override
  int get hashCode => (DeviceLocked).hashCode;
}

/// The data type isn't supported on this platform or OS version.
final class UnsupportedDataType extends HealthError {
  const UnsupportedDataType(this.type);
  final HealthDataType type;
  @override
  HealthErrorCode get code => HealthErrorCode.notSupported;
  @override
  String get message =>
      '${type.displayName} is not supported on this platform.';
  @override
  bool operator ==(Object other) =>
      other is UnsupportedDataType && other.type == type;
  @override
  int get hashCode => Object.hash(runtimeType, type);
}

/// Another permission request is still showing on screen. Android can only
/// show one Health Connect permission screen at a time.
///
/// `LiveHealthSource` already queues overlapping `requestAuthorization`
/// calls from Dart, so you normally only see this when several Flutter
/// engines share one activity.
final class AuthorizationInProgress extends HealthError {
  const AuthorizationInProgress();
  @override
  HealthErrorCode get code => HealthErrorCode.authorizationInProgress;
  @override
  String get message => 'A health permission request is already in progress.';
  @override
  String? get recoverySuggestion =>
      'Wait for the current permission request to finish, then try again.';
  @override
  bool operator ==(Object other) => other is AuthorizationInProgress;
  @override
  int get hashCode => (AuthorizationInProgress).hashCode;
}

/// A date range with `start` after `end`.
final class InvalidDateRange extends HealthError {
  const InvalidDateRange();
  @override
  HealthErrorCode get code => HealthErrorCode.invalidArgument;
  @override
  String get message => 'Start date must be before or equal to end date.';
  @override
  bool operator ==(Object other) => other is InvalidDateRange;
  @override
  int get hashCode => (InvalidDateRange).hashCode;
}

/// An incremental-sync anchor is no longer valid (Health Connect change
/// tokens expire after ~30 days). Do a full read and start a new sync.
final class SyncAnchorExpired extends HealthError {
  const SyncAnchorExpired();
  @override
  HealthErrorCode get code => HealthErrorCode.anchorExpired;
  @override
  String get message => 'The sync anchor has expired.';
  @override
  String? get recoverySuggestion =>
      'Call changes() without an anchor to start a fresh sync.';
  @override
  bool operator ==(Object other) => other is SyncAnchorExpired;
  @override
  int get hashCode => (SyncAnchorExpired).hashCode;
}
