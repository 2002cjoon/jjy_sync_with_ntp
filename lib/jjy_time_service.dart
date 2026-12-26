import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:ntp/ntp.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef NtpTimeFetcher = Future<DateTime> Function({
  required String lookUpAddress,
  required Duration timeout,
});

typedef ClockProvider = DateTime Function();
typedef CustomServersLoader = Future<String?> Function();
typedef CustomServersSaver = Future<bool> Function(String json);

enum AddServerError {
  emptyAddress,
  hasScheme,
  invalidFormat,
  duplicate,
}

class AddServerResult {
  final int? index;
  final AddServerError? error;

  const AddServerResult.success(this.index) : error = null;
  const AddServerResult.failure(this.error) : index = null;

  bool get isSuccess => index != null && error == null;
}

class JJYTimeService {
  static const String customServersStorageKey = 'custom_ntp_servers';

  static final JJYTimeService _instance = JJYTimeService._internal();
  factory JJYTimeService() => _instance;
  JJYTimeService._internal()
      : _ntpFetcher = _defaultNtpFetcher,
        _clockProvider = DateTime.now,
        _customServersLoader = _defaultLoadCustomServers,
        _customServersSaver = _defaultSaveCustomServers;

  @visibleForTesting
  JJYTimeService.forTesting({
    NtpTimeFetcher? ntpFetcher,
    ClockProvider? clockProvider,
    CustomServersLoader? customServersLoader,
    CustomServersSaver? customServersSaver,
  })  : _ntpFetcher = ntpFetcher ?? _defaultNtpFetcher,
        _clockProvider = clockProvider ?? DateTime.now,
        _customServersLoader = customServersLoader ?? _noOpLoader,
        _customServersSaver = customServersSaver ?? _noOpSaver;

  static Future<DateTime> _defaultNtpFetcher({
    required String lookUpAddress,
    required Duration timeout,
  }) {
    return NTP.now(lookUpAddress: lookUpAddress, timeout: timeout);
  }

  static Future<String?> _defaultLoadCustomServers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(customServersStorageKey);
    } on MissingPluginException {
      return null;
    }
  }

  static Future<bool> _defaultSaveCustomServers(String json) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return await prefs.setString(customServersStorageKey, json);
    } on MissingPluginException {
      return false;
    }
  }

  static Future<String?> _noOpLoader() async => null;
  static Future<bool> _noOpSaver(String json) async => true;

  static final RegExp _hostnameLabelPattern =
      RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');
  static final RegExp _digitsOnlyPattern = RegExp(r'^\d+$');

  final NtpTimeFetcher _ntpFetcher;
  final ClockProvider _clockProvider;
  final CustomServersLoader _customServersLoader;
  final CustomServersSaver _customServersSaver;

  int _deviceTimeOffset = 0;
  bool _isSynced = false;
  String _activeServerName = "미동기화 (로컬 시계)";
  String? _activeServerAddress;

  int get deviceTimeOffset => _deviceTimeOffset;
  bool get isSynced => _isSynced;
  String get activeServerName => _activeServerName;
  String? get activeServerAddress => _activeServerAddress;

  static const List<Map<String, String>> _defaultServers = [
    {'name': '일본 국립정보통신연 (NICT)', 'address': 'ntp.nict.jp'},
    {'name': '한국 표준시 서버 (KR Pool)', 'address': 'kr.pool.ntp.org'},
    {'name': '구글 공용 (Google Time)', 'address': 'time.google.com'},
    {'name': '클라우드플레어 (Cloudflare)', 'address': 'time.cloudflare.com'},
  ];

  final List<Map<String, String>> _customServers = [];

  int get defaultServerCount => _defaultServers.length;
  int get customServerCount => _customServers.length;

  // UI에서 드롭다운 메뉴로 뿌려줄 서버 리스트 (기본 + 사용자 추가)
  List<Map<String, String>> get ntpServers => List.unmodifiable([
        ..._defaultServers,
        ..._customServers.map((s) => Map<String, String>.unmodifiable(s)),
      ]);

  bool isCustomServer(int index) {
    return index >= _defaultServers.length &&
        index < _defaultServers.length + _customServers.length;
  }

  static String normalizeAddress(String rawAddress) {
    return rawAddress.trim().toLowerCase();
  }

  static bool _isValidHostOrIp(String address) {
    if (address.isEmpty ||
        address.contains(RegExp(r'\s')) ||
        address.contains('/') ||
        address.contains('?') ||
        address.contains('#') ||
        address.contains('@')) {
      return false;
    }

    if (address.contains(':')) {
      try {
        Uri.parseIPv6Address(address);
        return true;
      } on FormatException {
        return false;
      }
    }

    try {
      Uri.parseIPv4Address(address);
      return true;
    } on FormatException {
      // Not an IPv4 address; fall through to hostname validation.
    }

    if (address.length > 253) return false;
    final labels = address.split('.');
    if (labels.any((label) => label.isEmpty || !_hostnameLabelPattern.hasMatch(label))) {
      return false;
    }
    if (_digitsOnlyPattern.hasMatch(labels.last)) {
      return false;
    }
    return true;
  }

  bool _containsAddress(String normalizedAddress) {
    return _defaultServers.any((s) => s['address']!.toLowerCase() == normalizedAddress) ||
        _customServers.any((s) => s['address']!.toLowerCase() == normalizedAddress);
  }

  AddServerError? validateCustomServerAddress(String rawAddress) {
    final address = normalizeAddress(rawAddress);
    if (address.isEmpty) return AddServerError.emptyAddress;
    if (address.contains('://')) return AddServerError.hasScheme;
    if (!_isValidHostOrIp(address)) return AddServerError.invalidFormat;
    if (_containsAddress(address)) return AddServerError.duplicate;
    return null;
  }

  /// 저장된 사용자 NTP 서버 목록을 불러옵니다.
  Future<void> loadCustomServers() async {
    final raw = await _customServersLoader();
    _customServers.clear();
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      for (final entry in decoded) {
        if (entry is! Map) continue;
        final rawAddress = entry['address'];
        if (rawAddress is! String) continue;
        final normalizedAddress = normalizeAddress(rawAddress);
        if (validateCustomServerAddress(normalizedAddress) != null) continue;

        final rawName = entry['name'];
        final trimmedName = rawName is String ? rawName.trim() : '';
        _customServers.add({
          'name': trimmedName.isEmpty ? normalizedAddress : trimmedName,
          'address': normalizedAddress,
        });
      }
    } on FormatException {
      // Ignore malformed persisted data and fall back to default servers.
    }
  }

  Future<void> _persistCustomServers() async {
    await _customServersSaver(jsonEncode(_customServers));
  }

  /// 사용자 지정 NTP 서버를 추가하고 저장합니다.
  Future<AddServerResult> addCustomServer({
    String? name,
    required String address,
  }) async {
    final normalizedAddress = normalizeAddress(address);
    final error = validateCustomServerAddress(normalizedAddress);
    if (error != null) {
      return AddServerResult.failure(error);
    }

    final trimmedName = (name ?? '').trim();
    _customServers.add({
      'name': trimmedName.isEmpty ? normalizedAddress : trimmedName,
      'address': normalizedAddress,
    });
    await _persistCustomServers();
    return AddServerResult.success(_defaultServers.length + _customServers.length - 1);
  }

  /// 사용자 지정 NTP 서버를 삭제하고 저장합니다. 기본 제공 서버는 삭제할 수 없습니다.
  Future<bool> removeCustomServer(int index) async {
    if (!isCustomServer(index)) return false;

    final removed = _customServers.removeAt(index - _defaultServers.length);
    if (_activeServerAddress == removed['address']) {
      _isSynced = false;
      _deviceTimeOffset = 0;
      _activeServerAddress = null;
      _activeServerName = "미동기화 (로컬 시계)";
    }
    await _persistCustomServers();
    return true;
  }

  /// 사용자가 선택한 특정 서버 번호(index)로 NTP 동기화를 시도합니다.
  Future<bool> synchronizeWithSpecificServer(int index) async {
    final servers = ntpServers;
    if (index < 0 || index >= servers.length) return false;

    final target = servers[index];
    try {
      DateTime ntpTime = await _ntpFetcher(
        lookUpAddress: target['address']!,
        timeout: const Duration(seconds: 4),
      );

      DateTime localTime = _clockProvider();
      _deviceTimeOffset = ntpTime.difference(localTime).inMilliseconds;

      _isSynced = true;
      _activeServerAddress = target['address']!;
      _activeServerName = target['name']!;
      return true;
    } catch (e) {
      _isSynced = false;
      _deviceTimeOffset = 0;
      _activeServerAddress = null;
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
