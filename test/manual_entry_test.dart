import 'package:flutter_test/flutter_test.dart';
import 'package:health_sync_kit/health_sync_kit.dart';

/// History permission and manual-entry filtering. Values are synthetic.
void main() {
  final day1 = DateTime(2026, 3, 2);
  final day2 = DateTime(2026, 3, 3);
  final range = DateRange(day1, DateTime(2026, 3, 4));
  DateTime at(DateTime d, int h) => d.add(Duration(hours: h));

  group('RecordingMethod parsing', () {
    Map<Object?, Object?> base([Map<String, Object?> extra = const {}]) => {
          'id': '1',
          'start': day1.millisecondsSinceEpoch,
          'end': day1.millisecondsSinceEpoch,
          ...extra,
        };

    test('fromName: known names, anything else unknown', () {
      expect(RecordingMethod.fromName('manual'), RecordingMethod.manual);
      expect(RecordingMethod.fromName('automatic'), RecordingMethod.automatic);
      expect(RecordingMethod.fromName('active'), RecordingMethod.active);
      expect(RecordingMethod.fromName('x'), RecordingMethod.unknown);
      expect(RecordingMethod.fromName(null), RecordingMethod.unknown);
    });

    test('QuantitySample, SleepSample and Workout read recordingMethod', () {
      final q = QuantitySample.fromMap(
          base({'type': 'steps', 'value': 10, 'recordingMethod': 'manual'}));
      expect(q.isManualEntry, isTrue);
      final s = SleepSample.fromMap(
          base({'stage': 'deep', 'recordingMethod': 'automatic'}));
      expect(s.recordingMethod, RecordingMethod.automatic);
      expect(s.isManualEntry, isFalse);
      final w = Workout.fromMap(
          base({'activityType': 'running', 'recordingMethod': 'manual'}));
      expect(w.isManualEntry, isTrue);
    });

    test('missing key (older native code) is unknown, not manual', () {
      final q = QuantitySample.fromMap(base({'type': 'steps', 'value': 1}));
      expect(q.recordingMethod, RecordingMethod.unknown);
      expect(q.isManualEntry, isFalse);
    });
  });

  group('history permission', () {
    test('not requested: history is null', () async {
      final c = HealthSyncClient(source: MockHealthSource());
      final r = await c.requestAuthorization({HealthDataType.steps});
      expect(r.history, isNull);
      expect(await c.historyAuthorizationStatus(),
          AuthorizationStatus.notDetermined);
    });

    test('requested and granted', () async {
      final c = HealthSyncClient(source: MockHealthSource());
      final r = await c
          .requestAuthorization({HealthDataType.steps}, includeHistory: true);
      expect(r.history, AuthorizationStatus.authorized);
      expect(
          await c.historyAuthorizationStatus(), AuthorizationStatus.authorized);
    });

    test('denied does not count as a denied type', () async {
      final c = HealthSyncClient(source: MockHealthSource(grantAll: false));
      final r = await c.requestAuthorization({}, includeHistory: true);
      expect(r.history, AuthorizationStatus.denied);
      expect(r.anyDenied, isFalse);
    });

    test('unsupported Health Connect', () async {
      final c = HealthSyncClient(
          source: MockHealthSource()..historySupported = false);
      final r = await c
          .requestAuthorization({HealthDataType.steps}, includeHistory: true);
      expect(r.history, AuthorizationStatus.unsupported);
      expect(r.allGranted, isTrue);
    });
  });

  group('excludeManualEntries', () {
    MockHealthSource seed() => MockHealthSource()
      ..addQuantity(HealthDataType.steps, 4000,
          start: at(day1, 9), recordingMethod: RecordingMethod.automatic)
      ..addQuantity(HealthDataType.steps, 50000,
          start: at(day1, 12), recordingMethod: RecordingMethod.manual)
      ..addQuantity(HealthDataType.steps, 3000, start: at(day2, 9))
      ..addSleep(SleepStage.core,
          start: at(day1, -1), end: at(day1, 6), sourceName: 'Watch')
      ..addSleep(SleepStage.asleep,
          start: at(day2, -2),
          end: at(day2, 9),
          sourceName: 'Typed',
          recordingMethod: RecordingMethod.manual)
      ..addWorkout(WorkoutActivityType.running,
          start: at(day1, 7), end: at(day1, 8))
      ..addWorkout(WorkoutActivityType.yoga,
          start: at(day2, 7),
          end: at(day2, 8),
          recordingMethod: RecordingMethod.manual);

    test('off by default: everything is returned', () async {
      final c = HealthSyncClient(source: seed());
      expect(await c.quantity(HealthDataType.steps, range), hasLength(3));
      expect(await c.workouts(range), hasLength(2));
      expect(await c.sleep(range), hasLength(2));
      final s = await c.statistics(HealthDataType.steps, range);
      expect(s.value, 57000);
    });

    test('raw samples, sleep and workouts drop manual entries', () async {
      final c = HealthSyncClient(source: seed(), excludeManualEntries: true);
      final q = await c.quantity(HealthDataType.steps, range);
      expect(q.map((s) => s.value), [4000, 3000]);
      final w = await c.workouts(range);
      expect(w.single.activityType, WorkoutActivityType.running);
      final sl = await c.sleep(range);
      expect(sl.single.sourceName, 'Watch');
      final nights = await c.sleepNights(range);
      expect(nights, hasLength(1));
    });

    test('statistics and daily recompute without manual entries', () async {
      final c = HealthSyncClient(source: seed(), excludeManualEntries: true);
      final s = await c.statistics(HealthDataType.steps, range);
      expect(s.value, 7000);
      expect(s.deduplicated, isFalse);
      final d = await c.daily(HealthDataType.steps, range);
      expect(d.map((v) => v.value), [4000, 3000]);
    });

    test('per-call excludeManual overrides the client setting', () async {
      final on = HealthSyncClient(source: seed(), excludeManualEntries: true);
      expect(
          (await on.statistics(HealthDataType.steps, range,
                  excludeManual: false))
              .value,
          57000);
      final off = HealthSyncClient(source: seed());
      expect(
          (await off.daily(HealthDataType.steps, range, excludeManual: true))
              .map((v) => v.value),
          [4000, 3000]);
    });

    test('no manual entries in range: platform aggregate is used', () async {
      final src = MockHealthSource()
        ..addQuantity(HealthDataType.steps, 4000, start: at(day1, 9));
      final c = HealthSyncClient(source: src, excludeManualEntries: true);
      final s = await c.statistics(HealthDataType.steps, range);
      expect(s.value, 4000);
      expect(s.deduplicated, isTrue);
    });

    test('changes() is never filtered', () async {
      final src = MockHealthSource();
      final c = HealthSyncClient(source: src, excludeManualEntries: true);
      final first = await c.changes(HealthDataType.steps);
      src.addQuantity(HealthDataType.steps, 50000,
          start: at(day1, 12), recordingMethod: RecordingMethod.manual);
      final ch = await c.changes(HealthDataType.steps, anchor: first.anchor);
      expect(ch.added.single.isManualEntry, isTrue);
    });

    test('writeQuantity marks the mock sample manual', () async {
      final src = MockHealthSource();
      await src.writeQuantity(HealthDataType.weight, 70, start: at(day1, 8));
      final q = await src.quantity(HealthDataType.weight, range);
      expect(q.single.isManualEntry, isTrue);
    });
  });
}
