import 'package:flutter_test/flutter_test.dart';
import 'package:jjy_sync_with_ntp/jjy_time_service.dart';

void main() {
  group('JJYTimeService', () {
    test('configures valid NTP server hostnames without URL scheme prefix', () {
      final service = JJYTimeService.forTesting();

      expect(service.ntpServers, isNotEmpty);
      for (final server in service.ntpServers) {
        final address = server['address']!;
        expect(address, isNotEmpty);
        expect(address.contains('://'), isFalse,
            reason: 'Server address "$address" should be a bare hostname');
      }
      expect(
        service.ntpServers.map((s) => s['address']),
        containsAll(['ntp.nict.jp', 'kr.pool.ntp.org', 'time.google.com', 'time.cloudflare.com']),
      );
    });

    test('calculates deviceTimeOffset and formatted time on successful sync', () async {
      final localClock = DateTime(2026, 12, 5, 10, 0, 0);
      final remoteClock = DateTime(2026, 12, 5, 10, 0, 2, 500);
      String? requestedAddress;

      final service = JJYTimeService.forTesting(
        clockProvider: () => localClock,
        ntpFetcher: ({required lookUpAddress, required timeout}) async {
          requestedAddress = lookUpAddress;
          return remoteClock;
        },
      );

      final ok = await service.synchronizeWithSpecificServer(2);

      expect(ok, isTrue);
      expect(requestedAddress, equals('time.google.com'));
      expect(service.isSynced, isTrue);
      expect(service.deviceTimeOffset, equals(2500));
      expect(service.activeServerName, equals('구글 공용 (Google Time)'));
      expect(service.now, equals(remoteClock));
      expect(service.getFormattedTrueTime(), equals('10:00:02'));
    });

    test('resets sync state when NTP fetch fails', () async {
      final localClock = DateTime(2026, 12, 5, 10, 0, 0);
      var shouldFail = false;

      final service = JJYTimeService.forTesting(
        clockProvider: () => localClock,
        ntpFetcher: ({required lookUpAddress, required timeout}) async {
          if (shouldFail) throw Exception('network error');
          return localClock.add(const Duration(seconds: 5));
        },
      );

      expect(await service.synchronizeWithSpecificServer(0), isTrue);
      expect(service.deviceTimeOffset, equals(5000));

      shouldFail = true;
      expect(await service.synchronizeWithSpecificServer(0), isFalse);
      expect(service.isSynced, isFalse);
      expect(service.deviceTimeOffset, equals(0));
      expect(service.now, equals(localClock));
    });

    test('returns false for invalid server index', () async {
      final service = JJYTimeService.forTesting();

      expect(await service.synchronizeWithSpecificServer(-1), isFalse);
      expect(await service.synchronizeWithSpecificServer(999), isFalse);
    });

    test('computes exact remaining duration until next second boundary', () async {
      var currentClock = DateTime(2026, 12, 5, 10, 0, 0, 500);
      final service = JJYTimeService.forTesting(
        clockProvider: () => currentClock,
        ntpFetcher: ({required lookUpAddress, required timeout}) async {
          return currentClock.add(const Duration(milliseconds: 250));
        },
      );

      expect(
        service.timeUntilNextSecond(DateTime(2026, 12, 5, 10, 0, 0, 0, 0)),
        equals(const Duration(seconds: 1)),
      );
      expect(
        service.timeUntilNextSecond(DateTime(2026, 12, 5, 10, 0, 0, 500, 0)),
        equals(const Duration(milliseconds: 500)),
      );
      expect(
        service.timeUntilNextSecond(DateTime(2026, 12, 5, 10, 0, 0, 999, 400)),
        equals(const Duration(microseconds: 600)),
      );

      // With +250 ms NTP offset, 10:00:00.500 -> true time 10:00:00.750 -> 250 ms left.
      await service.synchronizeWithSpecificServer(0);
      expect(service.timeUntilNextSecond(), equals(const Duration(milliseconds: 250)));
    });
  });
}
