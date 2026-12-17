import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:ntp/ntp.dart';

typedef NtpTimeFetcher = Future<DateTime> Function({
  required String lookUpAddress,
  required Duration timeout,
});

typedef ClockProvider = DateTime Function();

class JJYTimeService {
  static final JJYTimeService _instance = JJYTimeService._internal();
  factory JJYTimeService() => _instance;
  JJYTimeService._internal()
      : _ntpFetcher = _defaultNtpFetcher,
        _clockProvider = DateTime.now;

  @visibleForTesting
  JJYTimeService.forTesting({
    NtpTimeFetcher? ntpFetcher,
    ClockProvider? clockProvider,
  })  : _ntpFetcher = ntpFetcher ?? _defaultNtpFetcher,
        _clockProvider = clockProvider ?? DateTime.now;

  static Future<DateTime> _defaultNtpFetcher({
    required String lookUpAddress,
    required Duration timeout,
  }) {
    return NTP.now(lookUpAddress: lookUpAddress, timeout: timeout);
  }

  final NtpTimeFetcher _ntpFetcher;
  final ClockProvider _clockProvider;

  int _deviceTimeOffset = 0;
  bool _isSynced = false;
  String _activeServerName = "미동기화 (로컬 시계)";

  int get deviceTimeOffset => _deviceTimeOffset;
  bool get isSynced => _isSynced;
  String get activeServerName => _activeServerName;

  // UI에서 드롭다운 메뉴로 뿌려줄 서버 리스트 리얼 타임 노출
  final List<Map<String, String>> ntpServers = [
    {'name': '일본 국립정보통신연 (NICT)', 'address': 'ntp.nict.jp'},
    {'name': '한국 표준시 서버 (KR Pool)', 'address': 'kr.pool.ntp.org'},
    {'name': '구글 공용 (Google Time)', 'address': 'time.google.com'},
    {'name': '클라우드플레어 (Cloudflare)', 'address': 'time.cloudflare.com'},
  ];

  /// 사용자가 선택한 특정 서버 번호(index)로 NTP 동기화를 시도합니다.
  Future<bool> synchronizeWithSpecificServer(int index) async {
    if (index < 0 || index >= ntpServers.length) return false;

    final target = ntpServers[index];
    try {
      DateTime ntpTime = await _ntpFetcher(
        lookUpAddress: target['address']!,
        timeout: const Duration(seconds: 4),
      );

      DateTime localTime = _clockProvider();
      _deviceTimeOffset = ntpTime.difference(localTime).inMilliseconds;

      _isSynced = true;
      _activeServerName = target['name']!;
      return true;
    } catch (e) {
      _isSynced = false;
      _deviceTimeOffset = 0;
      _activeServerName = "연결 실패 (로컬 시계 사용)";
      return false;
    }
  }

  DateTime get now {
    final current = _clockProvider();
    if (!_isSynced) return current;
    return current.add(Duration(milliseconds: _deviceTimeOffset));
  }

  /// 다음 정각 초 경계(.000)까지 남은 시간을 마이크로초 단위로 반환합니다.
  Duration timeUntilNextSecond([DateTime? reference]) {
    final current = reference ?? now;
    final subSecondUs = (current.millisecond * 1000) + current.microsecond;
    final remainingUs = Duration.microsecondsPerSecond - subSecondUs;
    return Duration(
      microseconds: remainingUs <= 0 ? Duration.microsecondsPerSecond : remainingUs,
    );
  }

  String getFormattedTrueTime() {
    final trueTime = now;
    final hour = trueTime.hour.toString().padLeft(2, '0');
    final minute = trueTime.minute.toString().padLeft(2, '0');
    final second = trueTime.second.toString().padLeft(2, '0');
    return "$hour:$minute:$second";
  }
}
