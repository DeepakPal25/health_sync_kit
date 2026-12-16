import 'package:flutter_test/flutter_test.dart';
import 'package:health_sync_kit/health_sync_kit.dart';

/// authorizationRequestStatus: whether requestAuthorization would prompt,
/// through the mock source and the client.
void main() {
  late MockHealthSource source;
  late HealthSyncClient client;

  setUp(() {
    source = MockHealthSource();
    client = HealthSyncClient(source: source);
  });

  test('shouldRequest before any request, unnecessary after', () async {
    final types = {HealthDataType.steps, HealthDataType.heartRate};
    expect(await client.authorizationRequestStatus(types),
        AuthorizationRequestStatus.shouldRequest);
    await client.requestAuthorization(types);
    expect(await client.authorizationRequestStatus(types),
        AuthorizationRequestStatus.unnecessary);
  });

  test('a new type makes it shouldRequest again', () async {
    await client.requestAuthorization({HealthDataType.steps});
    expect(
        await client.authorizationRequestStatus(
            {HealthDataType.steps, HealthDataType.sleep}),
        AuthorizationRequestStatus.shouldRequest);
  });

  test('write types count', () async {
    await client.requestAuthorization({HealthDataType.steps});
    expect(
        await client.authorizationRequestStatus({HealthDataType.steps},
            write: {HealthDataType.weight}),
        AuthorizationRequestStatus.shouldRequest);
    await client.requestAuthorization({}, write: {HealthDataType.weight});
    expect(
        await client.authorizationRequestStatus({HealthDataType.steps},
            write: {HealthDataType.weight}),
        AuthorizationRequestStatus.unnecessary);
  });

  test('denied still counts as asked (unnecessary), like HealthKit', () async {
    source.grantAll = false;
    await client.requestAuthorization({HealthDataType.steps});
    expect(await client.authorizationRequestStatus({HealthDataType.steps}),
        AuthorizationRequestStatus.unnecessary);
  });

  test('unsupported types are ignored', () async {
    source.supported = {HealthDataType.steps};
    await client.requestAuthorization({HealthDataType.steps});
    expect(
        await client.authorizationRequestStatus(
            {HealthDataType.steps, HealthDataType.sleep}),
        AuthorizationRequestStatus.unnecessary);
  });

  test('empty request is unnecessary', () async {
    expect(await client.authorizationRequestStatus({}),
        AuthorizationRequestStatus.unnecessary);
  });

  test('history and background count where supported', () async {
    await client.requestAuthorization({HealthDataType.steps});
    expect(
        await client.authorizationRequestStatus({HealthDataType.steps},
            includeHistory: true),
        AuthorizationRequestStatus.shouldRequest);
    expect(
        await client.authorizationRequestStatus({HealthDataType.steps},
            includeBackground: true),
        AuthorizationRequestStatus.shouldRequest);
    await client.requestAuthorization({HealthDataType.steps},
        includeHistory: true, includeBackground: true);
    expect(
        await client.authorizationRequestStatus({HealthDataType.steps},
            includeHistory: true, includeBackground: true),
        AuthorizationRequestStatus.unnecessary);
  });

  test('history and background are ignored where unsupported', () async {
    source.features = {};
    await client.requestAuthorization({HealthDataType.steps});
    expect(
        await client.authorizationRequestStatus({HealthDataType.steps},
            includeHistory: true, includeBackground: true),
        AuthorizationRequestStatus.unnecessary);
  });

  test('throws when the store is unavailable', () async {
    source.availabilityValue = HealthAvailability.notInstalled;
    expect(client.authorizationRequestStatus({HealthDataType.steps}),
        throwsA(isA<HealthDataNotAvailable>()));
    expect(source.authorizationRequestStatus({HealthDataType.steps}),
        throwsA(isA<HealthDataNotAvailable>()));
  });

  test('fromName maps unknown values to unknown', () {
    expect(AuthorizationRequestStatus.fromName('shouldRequest'),
        AuthorizationRequestStatus.shouldRequest);
    expect(AuthorizationRequestStatus.fromName('later'),
        AuthorizationRequestStatus.unknown);
    expect(AuthorizationRequestStatus.fromName(null),
        AuthorizationRequestStatus.unknown);
  });
}
