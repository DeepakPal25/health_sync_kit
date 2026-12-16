import 'package:flutter_test/flutter_test.dart';
import 'package:health_sync_kit/health_sync_kit.dart';

/// Background-read permission and Health Connect feature checks, through the
/// mock source.
void main() {
  group('background permission', () {
    test('not requested: background is null', () async {
      final c = HealthSyncClient(source: MockHealthSource());
      final r = await c.requestAuthorization({HealthDataType.steps});
      expect(r.background, isNull);
      expect(await c.backgroundAuthorizationStatus(),
          AuthorizationStatus.notDetermined);
    });

    test('requested and granted', () async {
      final c = HealthSyncClient(source: MockHealthSource());
      final r = await c.requestAuthorization({HealthDataType.steps},
          includeBackground: true);
      expect(r.background, AuthorizationStatus.authorized);
      expect(r.history, isNull, reason: 'history was not requested');
      expect(await c.backgroundAuthorizationStatus(),
          AuthorizationStatus.authorized);
    });

    test('requested alone still reaches the source', () async {
      final c = HealthSyncClient(source: MockHealthSource());
      final r = await c.requestAuthorization({}, includeBackground: true);
      expect(r.background, AuthorizationStatus.authorized);
    });

    test('denied does not count as a denied type', () async {
      final c = HealthSyncClient(source: MockHealthSource(grantAll: false));
      final r = await c.requestAuthorization({}, includeBackground: true);
      expect(r.background, AuthorizationStatus.denied);
      expect(r.anyDenied, isFalse);
    });

    test('unsupported Health Connect', () async {
      final c = HealthSyncClient(
          source: MockHealthSource()..backgroundSupported = false);
      final r = await c.requestAuthorization({HealthDataType.steps},
          includeBackground: true, includeHistory: true);
      expect(r.background, AuthorizationStatus.unsupported);
      expect(r.history, AuthorizationStatus.authorized);
      expect(r.allGranted, isTrue);
      expect(await c.backgroundAuthorizationStatus(),
          AuthorizationStatus.unsupported);
    });
  });

  group('isFeatureAvailable', () {
    test('all features by default', () async {
      final c = HealthSyncClient(source: MockHealthSource());
      for (final f in HealthFeature.values) {
        expect(await c.isFeatureAvailable(f), isTrue, reason: f.name);
      }
    });

    test('follows features and the history/background shortcuts', () async {
      final m = MockHealthSource()
        ..features = {HealthFeature.skinTemperature}
        ..historySupported = true;
      final c = HealthSyncClient(source: m);
      expect(await c.isFeatureAvailable(HealthFeature.skinTemperature), isTrue);
      expect(await c.isFeatureAvailable(HealthFeature.readHistory), isTrue);
      expect(
          await c.isFeatureAvailable(HealthFeature.readInBackground), isFalse);
      expect(m.backgroundSupported, isFalse);
      m.backgroundSupported = true;
      expect(
          await c.isFeatureAvailable(HealthFeature.readInBackground), isTrue);
    });

    test('false when the health store is unavailable', () async {
      final c = HealthSyncClient(
          source: MockHealthSource(
              availabilityValue: HealthAvailability.notInstalled));
      expect(await c.isFeatureAvailable(HealthFeature.readHistory), isFalse);
    });

    test('fromName: known names, anything else null', () {
      expect(HealthFeature.fromName('readInBackground'),
          HealthFeature.readInBackground);
      expect(HealthFeature.fromName('futureFeature'), isNull);
      expect(HealthFeature.fromName(null), isNull);
    });
  });
}
