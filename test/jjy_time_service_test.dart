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

    test('validates, adds, persists, reloads, and syncs custom NTP servers', () async {
      String? storedJson;
      String? requestedAddress;
      final localClock = DateTime(2026, 12, 5, 10, 0, 0);

      final service = JJYTimeService.forTesting(
        clockProvider: () => localClock,
        ntpFetcher: ({required lookUpAddress, required timeout}) async {
          requestedAddress = lookUpAddress;
          return localClock.add(const Duration(seconds: 3));
        },
        customServersLoader: () async => storedJson,
        customServersSaver: (json) async {
          storedJson = json;
          return true;
        },
      );

      expect(
        (await service.addCustomServer(address: '   ')).error,
        equals(AddServerError.emptyAddress),
      );
      expect(
        (await service.addCustomServer(address: 'http://time.windows.com')).error,
        equals(AddServerError.hasScheme),
      );
      expect(
        (await service.addCustomServer(address: 'time.windows.com:123')).error,
        equals(AddServerError.invalidFormat),
      );
      expect(
        (await service.addCustomServer(address: '999.999.999.999')).error,
        equals(AddServerError.invalidFormat),
      );
      expect(
        (await service.addCustomServer(address: 'time.windows.com/ntp')).error,
        equals(AddServerError.invalidFormat),
      );
      expect(
        (await service.addCustomServer(address: 'bad host')).error,
        equals(AddServerError.invalidFormat),
      );
      expect(
        (await service.addCustomServer(address: '12345')).error,
        equals(AddServerError.invalidFormat),
      );
      expect(
        (await service.addCustomServer(address: 'NTP.NICT.JP')).error,
        equals(AddServerError.duplicate),
      );

      // Without custom name, display name defaults to normalized hostname.
      final firstResult = await service.addCustomServer(address: '  Time.Windows.COM ');
      expect(firstResult.isSuccess, isTrue);
      expect(firstResult.index, equals(service.defaultServerCount));
      expect(service.ntpServers[firstResult.index!]['name'], equals('time.windows.com'));
      expect(service.ntpServers[firstResult.index!]['address'], equals('time.windows.com'));

      // Duplicate custom address (case-insensitive) is rejected.
      expect(
        (await service.addCustomServer(name: '중복', address: 'TIME.WINDOWS.COM')).error,
        equals(AddServerError.duplicate),
      );

      // Supports IPv4 and IPv6 addresses with custom names.
      final ipv4Result = await service.addCustomServer(name: 'NIST IPv4', address: '129.6.15.28');
      final ipv6Result = await service.addCustomServer(
        name: 'Google IPv6',
        address: '2001:4860:4806::',
      );
      expect(ipv4Result.isSuccess, isTrue);
      expect(ipv6Result.isSuccess, isTrue);
      expect(service.customServerCount, equals(3));

      // Reload into a fresh instance from persisted JSON.
      final reloaded = JJYTimeService.forTesting(
        clockProvider: () => localClock,
        ntpFetcher: ({required lookUpAddress, required timeout}) async {
          requestedAddress = lookUpAddress;
          return localClock.add(const Duration(seconds: 3));
        },
        customServersLoader: () async => storedJson,
        customServersSaver: (json) async {
          storedJson = json;
          return true;
        },
      );
      await reloaded.loadCustomServers();

      expect(reloaded.customServerCount, equals(3));
      expect(reloaded.ntpServers[4]['address'], equals('time.windows.com'));
      expect(reloaded.ntpServers[5]['name'], equals('NIST IPv4'));
      expect(reloaded.ntpServers[6]['address'], equals('2001:4860:4806::'));

      expect(await reloaded.synchronizeWithSpecificServer(4), isTrue);
      expect(requestedAddress, equals('time.windows.com'));
      expect(reloaded.isSynced, isTrue);
      expect(reloaded.deviceTimeOffset, equals(3000));
    });

    test('protects default servers and resets sync when active custom server is removed', () async {
      String? storedJson;
      final localClock = DateTime(2026, 12, 5, 10, 0, 0);

      final service = JJYTimeService.forTesting(
        clockProvider: () => localClock,
        ntpFetcher: ({required lookUpAddress, required timeout}) async {
          return localClock.add(const Duration(seconds: 2));
        },
        customServersLoader: () async => storedJson,
        customServersSaver: (json) async {
          storedJson = json;
          return true;
        },
      );

      expect(await service.removeCustomServer(0), isFalse);
      expect(await service.removeCustomServer(3), isFalse);

      final added = await service.addCustomServer(name: 'Custom', address: 'pool.ntp.org');
      expect(added.isSuccess, isTrue);
      expect(await service.synchronizeWithSpecificServer(added.index!), isTrue);
      expect(service.isSynced, isTrue);

      expect(await service.removeCustomServer(added.index!), isTrue);
      expect(service.customServerCount, equals(0));
      expect(service.isSynced, isFalse);
      expect(service.deviceTimeOffset, equals(0));
      expect(storedJson, equals('[]'));
    });

    test('ignores malformed or duplicate entries when loading custom servers', () async {
      final broken = JJYTimeService.forTesting(
        customServersLoader: () async => '{not valid json',
      );
      await broken.loadCustomServers();
      expect(broken.customServerCount, equals(0));

      final filtered = JJYTimeService.forTesting(
        customServersLoader: () async =>
            '[{"name":"Dup","address":"ntp.nict.jp"},'
            '{"name":"Bad","address":"https://evil.example"},'
            '{"name":"","address":"time.windows.com"},'
            '{"name":"DupCustom","address":"TIME.WINDOWS.COM"}]',
      );
      await filtered.loadCustomServers();
      expect(filtered.customServerCount, equals(1));
      expect(filtered.ntpServers[4]['name'], equals('time.windows.com'));
      expect(filtered.ntpServers[4]['address'], equals('time.windows.com'));
    });
  });
}
