import 'package:flutter_test/flutter_test.dart';
import 'package:health_sync_kit/health_sync_kit.dart';

/// Paged and limited reads, and structured error codes. Values are synthetic.
void main() {
  final now = DateTime(2026, 11, 18, 10);
  final range = DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 18));
  DateTime at(int day, [int hour = 8]) => DateTime(2026, 11, day, hour);

  late MockHealthSource source;
  late HealthSyncClient client;

  setUp(() {
    source = MockHealthSource();
    client = HealthSyncClient(source: source, clock: () => now);
    for (var d = 1; d <= 10; d++) {
      source.addQuantity(HealthDataType.weight, 70.0 + d, start: at(d));
    }
  });

  group('MockHealthSource.quantityPage', () {
    test('walks all samples oldest first without gaps or repeats', () async {
      final seen = <double>[];
      String? token;
      var pages = 0;
      do {
        final page = await source.quantityPage(HealthDataType.weight, range,
            pageSize: 3, pageToken: token);
        seen.addAll(page.samples.map((s) => s.value));
        token = page.nextPageToken;
        pages++;
      } while (token != null);
      expect(pages, 4);
      expect(seen, [for (var d = 1; d <= 10; d++) 70.0 + d]);
    });

    test('newestFirst reverses the order', () async {
      final page = await source.quantityPage(HealthDataType.weight, range,
          pageSize: 2, newestFirst: true);
      expect(page.samples.map((s) => s.value), [80.0, 79.0]);
      expect(page.hasMore, isTrue);
    });

    test('invalid token and page size', () async {
      await expectLater(
          source.quantityPage(HealthDataType.weight, range, pageToken: 'x'),
          throwsA(isA<QueryFailed>().having(
              (e) => e.code, 'code', HealthErrorCode.invalidArgument)));
      expect(
          () => source.quantityPage(HealthDataType.weight, range,
              pageSize: QuantityPage.maxSize + 1),
          throwsArgumentError);
    });
  });

  group('HealthSyncClient', () {
    test('quantityPages streams pages lazily', () async {
      final pages = await client
          .quantityPages(HealthDataType.weight, range, pageSize: 4)
          .toList();
      expect(pages.map((p) => p.length), [4, 4, 2]);

      source.queryCount = 0;
      await client
          .quantityPages(HealthDataType.weight, range, pageSize: 4)
          .first;
      expect(source.queryCount, 1, reason: 'only the first page is read');
    });

    test('quantityPages drops manual entries per page', () async {
      source.addQuantity(HealthDataType.weight, 99,
          start: at(11), recordingMethod: RecordingMethod.manual);
      final filtered = HealthSyncClient(
          source: source, clock: () => now, excludeManualEntries: true);
      final all = await filtered
          .quantityPages(HealthDataType.weight, range, pageSize: 4)
          .expand((p) => p)
          .toList();
      expect(all, hasLength(10));
      expect(all.any((s) => s.value == 99), isFalse);
    });

    test('newest returns the newest N, newest first', () async {
      final last3 = await client.newest(HealthDataType.weight, count: 3);
      expect(last3.map((s) => s.value), [80.0, 79.0, 78.0]);
      final more = await client.newest(HealthDataType.weight, count: 50);
      expect(more, hasLength(10));
      expect(() => client.newest(HealthDataType.weight, count: 0),
          throwsArgumentError);
    });

    test('latest gives the current value or null', () async {
      expect((await client.latest(HealthDataType.weight))?.value, 80.0);
      expect(await client.latest(HealthDataType.bodyFatPercentage), isNull);
      final early = DateRange(DateTime(2026, 11, 1), DateTime(2026, 11, 4));
      expect(
          (await client.latest(HealthDataType.weight, range: early))?.value,
          73.0);
    });

    test('errors pass through with their code', () async {
      source.nextError = const RateLimitExceeded();
      await expectLater(
          client.latest(HealthDataType.weight),
          throwsA(isA<HealthError>()
              .having((e) => e.code, 'code', HealthErrorCode.rateLimitExceeded)
              .having((e) => e.isRetryable, 'isRetryable', isTrue)));
    });
  });

  group('HealthErrorCode', () {
    test('every error has a code; retryable ones are transient', () {
      expect(const HealthDataNotAvailable().code, HealthErrorCode.notAvailable);
      expect(const AuthorizationDenied([]).code,
          HealthErrorCode.permissionDenied);
      expect(const UnsupportedDataType(HealthDataType.steps).code,
          HealthErrorCode.notSupported);
      expect(const SyncAnchorExpired().code, HealthErrorCode.anchorExpired);
      expect(const DeviceLocked().code, HealthErrorCode.deviceLocked);
      expect(const QueryFailed('x').code, HealthErrorCode.unknown);
      expect(const QueryFailed('x').isRetryable, isFalse);
      expect(const AuthorizationDenied([]).isRetryable, isFalse);
      expect(const AuthorizationInProgress().isRetryable, isTrue);
      expect(
          HealthErrorCode.values.where((c) => c.isRetryable).toSet(),
          {
            HealthErrorCode.rateLimitExceeded,
            HealthErrorCode.deviceLocked,
            HealthErrorCode.unavailable,
            HealthErrorCode.authorizationInProgress,
          });
    });

    test('QueryFailed equality includes the code', () {
      expect(const QueryFailed('x'),
          isNot(const QueryFailed('x', code: HealthErrorCode.unavailable)));
      expect(HealthErrorCode.fromName('deviceLocked'),
          HealthErrorCode.deviceLocked);
      expect(HealthErrorCode.fromName('nope'), HealthErrorCode.unknown);
    });
  });
}
