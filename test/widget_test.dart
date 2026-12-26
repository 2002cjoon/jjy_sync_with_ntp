import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jjy_sync_with_ntp/jjy_time_service.dart';
import 'package:jjy_sync_with_ntp/l10n/app_localizations.dart';
import 'package:jjy_sync_with_ntp/main.dart';
import 'package:jjy_sync_with_ntp/screens/emulator_screen.dart';
import 'package:webview_flutter/webview_flutter.dart';

class FakeWebViewController extends Fake implements WebViewController {
  String? loadedHtml;
  JavaScriptMode? javaScriptMode;
  final Map<String, void Function(JavaScriptMessage)> channels = {};
  final List<String> executedScripts = [];

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {
    this.javaScriptMode = javaScriptMode;
  }

  @override
  Future<void> addJavaScriptChannel(
    String name, {
    required void Function(JavaScriptMessage) onMessageReceived,
  }) async {
    channels[name] = onMessageReceived;
  }

  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    loadedHtml = html;
  }

  @override
  Future<void> runJavaScript(String javaScript) async {
    executedScripts.add(javaScript);
  }
}

void main() {
  testWidgets('EmulatorScreen auto-syncs, toggles wakelock, and passes NTP offset', (
    WidgetTester tester,
  ) async {
    final fakeWebView = FakeWebViewController();
    final baseTime = DateTime(2026, 12, 5, 14, 30, 5);
    var currentOffsetMs = 1500;
    var fetchCount = 0;
    final wakelockEvents = <bool>[];

    final timeService = JJYTimeService.forTesting(
      clockProvider: () => baseTime,
      ntpFetcher: ({required lookUpAddress, required timeout}) async {
        fetchCount++;
        return baseTime.add(Duration(milliseconds: currentOffsetMs));
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EmulatorScreen(
          timeService: timeService,
          webViewController: fakeWebView,
          onWakelockChanged: (enabled) async => wakelockEvents.add(enabled),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('JJY Protocol Sync Emulator'), findsOneWidget);
    expect(fetchCount, equals(1));
    expect(find.text('동기화 성공! [일본 국립정보통신연 (NICT)] (+1500 ms)'), findsOneWidget);
    expect(find.text('14:30:06'), findsOneWidget);
    expect(fakeWebView.loadedHtml, isNotNull);
    expect(fakeWebView.channels.containsKey('JJYChannel'), isTrue);

    // Tap manual sync button and verify updated negative offset is reflected.
    currentOffsetMs = -250;
    await tester.tap(find.byIcon(Icons.sync));
    await tester.pumpAndSettle();

    expect(fetchCount, equals(2));
    expect(find.text('동기화 성공! [일본 국립정보통신연 (NICT)] (-250 ms)'), findsOneWidget);
    expect(find.text('14:30:04'), findsOneWidget);

    // Select another NTP server in dropdown and restore +1500 ms offset.
    currentOffsetMs = 1500;
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('구글 공용 (Google Time)').last);
    await tester.pumpAndSettle();

    expect(fetchCount, equals(3));
    expect(timeService.isSynced, isTrue);
    expect(timeService.deviceTimeOffset, equals(1500));
    expect(find.text('동기화 성공! [구글 공용 (Google Time)] (+1500 ms)'), findsOneWidget);

    // Switch to 40 kHz and start transmission.
    final chip40 = find.text('JJY 40 kHz');
    await tester.ensureVisible(chip40);
    await tester.tap(chip40);
    await tester.pump();

    final startButton = find.text('START EMULATOR');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pump();

    expect(fakeWebView.executedScripts, contains('startJJY(40, 1500);'));
    expect(wakelockEvents, equals([true]));
    expect(find.text('STOP EMULATOR'), findsOneWidget);
    expect(find.text('송출 중 화면 꺼짐 방지 유지 중'), findsOneWidget);

    // Simulate incoming telemetry from the WebView JS engine.
    fakeWebView.channels['JJYChannel']!.call(
      JavaScriptMessage(
        message: jsonEncode({
          'second': 9,
          'pulseType': 'M',
          'fullFrame': List.filled(60, 0),
        }),
      ),
    );
    await tester.pump();

    expect(find.text('#9'), findsOneWidget);
    expect(find.text('M'), findsOneWidget);

    // Stop transmission and verify wakelock is released.
    final stopButton = find.text('STOP EMULATOR');
    await tester.ensureVisible(stopButton);
    await tester.tap(stopButton);
    await tester.pump();

    expect(fakeWebView.executedScripts, contains('stopJJY();'));
    expect(wakelockEvents, equals([true, false]));
    expect(find.text('START EMULATOR'), findsOneWidget);
    expect(find.text('송출 중 화면 꺼짐 방지 유지 중'), findsNothing);
  });

  testWidgets('EmulatorScreen aligns digital clock to second boundary and releases wakelock on dispose', (
    WidgetTester tester,
  ) async {
    final fakeWebView = FakeWebViewController();
    var currentClock = DateTime(2026, 12, 5, 14, 30, 5, 990);
    final wakelockEvents = <bool>[];

    final timeService = JJYTimeService.forTesting(
      clockProvider: () => currentClock,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EmulatorScreen(
          timeService: timeService,
          webViewController: fakeWebView,
          autoSyncOnInit: false,
          onWakelockChanged: (enabled) async => wakelockEvents.add(enabled),
        ),
      ),
    );

    expect(find.text('14:30:05'), findsOneWidget);

    // Advance virtual clock across the exact second boundary (10 ms remaining).
    currentClock = DateTime(2026, 12, 5, 14, 30, 6, 2);
    await tester.pump(const Duration(milliseconds: 12));
    expect(find.text('14:30:06'), findsOneWidget);

    // Start transmission, then dispose screen without manually stopping.
    final startButton = find.text('START EMULATOR');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pump();
    expect(wakelockEvents, equals([true]));

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    expect(wakelockEvents, equals([true, false]));
  });

  testWidgets('EmulatorScreen supports adding, validating, syncing, and deleting custom NTP servers', (
    WidgetTester tester,
  ) async {
    final fakeWebView = FakeWebViewController();
    final baseTime = DateTime(2026, 12, 5, 14, 30, 5);
    String? storedJson;
    final requestedAddresses = <String>[];

    final timeService = JJYTimeService.forTesting(
      clockProvider: () => baseTime,
      ntpFetcher: ({required lookUpAddress, required timeout}) async {
        requestedAddresses.add(lookUpAddress);
        return baseTime.add(const Duration(milliseconds: 420));
      },
      customServersLoader: () async => storedJson,
      customServersSaver: (json) async {
        storedJson = json;
        return true;
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EmulatorScreen(
          timeService: timeService,
          webViewController: fakeWebView,
          autoSyncOnInit: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open server manager dialog.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('NTP 서버 관리'), findsOneWidget);
    expect(find.text('아직 추가된 사용자 서버가 없습니다.'), findsOneWidget);

    // Submitting empty address shows validation error.
    await tester.tap(find.text('서버 추가'));
    await tester.pump();
    expect(find.text('서버 주소를 입력해 주세요.'), findsOneWidget);

    // Submitting URL with scheme shows specific error.
    final addressField = find.widgetWithText(TextField, '서버 주소 (필수)');
    final nameField = find.widgetWithText(TextField, '표시 이름 (선택)');
    await tester.enterText(addressField, 'https://time.windows.com');
    await tester.tap(find.text('서버 추가'));
    await tester.pump();
    expect(find.text('http:// 등 프로토콜 없이 호스트명만 입력해 주세요.'), findsOneWidget);

    // Adding a valid custom server closes dialog, selects it, and syncs immediately.
    await tester.enterText(addressField, 'Time.Windows.com');
    await tester.enterText(nameField, '윈도우 타임');
    await tester.tap(find.text('서버 추가'));
    await tester.pumpAndSettle();

    expect(find.text('NTP 서버 관리'), findsNothing);
    expect(requestedAddresses, equals(['time.windows.com']));
    expect(find.text('동기화 성공! [윈도우 타임] (+420 ms)'), findsOneWidget);
    expect(storedJson, isNotNull);

    // Reopen dialog, verify custom server appears, and delete it.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('윈도우 타임'), findsWidgets);
    expect(find.text('time.windows.com'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('아직 추가된 사용자 서버가 없습니다.'), findsOneWidget);
    expect(timeService.customServerCount, equals(0));
    expect(timeService.isSynced, isFalse);

    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(find.text('선택한 사용자 서버가 삭제되었습니다. 다시 동기화하세요.'), findsOneWidget);
  });

  testWidgets('EmulatorScreen loads persisted custom servers on startup', (
    WidgetTester tester,
  ) async {
    final fakeWebView = FakeWebViewController();
    final timeService = JJYTimeService.forTesting(
      clockProvider: () => DateTime(2026, 12, 5, 14, 30, 5),
      customServersLoader: () async =>
          '[{"name":"사내 NTP","address":"ntp.internal.example"}]',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EmulatorScreen(
          timeService: timeService,
          webViewController: fakeWebView,
          autoSyncOnInit: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    expect(find.text('사내 NTP'), findsOneWidget);
    expect(find.text('ntp.internal.example'), findsOneWidget);
  });

  test('AppLocalizations resolves preferred locales with Korean fallback', () {
    expect(
      AppLocalizations.resolveLocaleList(
        const [Locale('en', 'US')],
        AppLocalizations.supportedLocales,
      ).languageCode,
      equals('en'),
    );
    expect(
      AppLocalizations.resolveLocaleList(
        const [Locale('ja', 'JP')],
        AppLocalizations.supportedLocales,
      ).languageCode,
      equals('ja'),
    );
    expect(
      AppLocalizations.resolveLocaleList(
        const [Locale('fr', 'FR'), Locale('en', 'GB')],
        AppLocalizations.supportedLocales,
      ).languageCode,
      equals('en'),
    );
    expect(
      AppLocalizations.resolveLocaleList(
        const [Locale('de', 'DE')],
        AppLocalizations.supportedLocales,
      ).languageCode,
      equals('ko'),
    );
  });

  testWidgets('JJYEmulatorApp loads saved locale and switches between ko, en, and ja live', (
    WidgetTester tester,
  ) async {
    final fakeWebView = FakeWebViewController();
    final baseTime = DateTime(2026, 12, 5, 14, 30, 5);
    String? savedLanguageCode = 'en';

    final timeService = JJYTimeService.forTesting(
      clockProvider: () => baseTime,
      ntpFetcher: ({required lookUpAddress, required timeout}) async {
        return baseTime.add(const Duration(milliseconds: 250));
      },
    );

    await tester.pumpWidget(
      JJYEmulatorApp(
        languageCodeLoader: () async => savedLanguageCode,
        languageCodeSaver: (code) async {
          savedLanguageCode = code;
          return true;
        },
        homeBuilder: (context, selectedLocale, onLocaleChanged) => EmulatorScreen(
          timeService: timeService,
          webViewController: fakeWebView,
          selectedLocale: selectedLocale,
          onLocaleChanged: onLocaleChanged,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Loaded English locale translates built-in server names and sync status.
    expect(find.text('Synced! [NICT Japan (NICT)] (+250 ms)'), findsOneWidget);

    // Open server manager dialog in English and trigger empty validation error.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Manage NTP Servers'), findsOneWidget);
    await tester.tap(find.text('Add Server'));
    await tester.pump();
    expect(find.text('Please enter a server address.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Switch live to Japanese via AppBar language menu.
    await tester.tap(find.byIcon(Icons.language));
    await tester.pumpAndSettle();
    await tester.tap(find.text('日本語'));
    await tester.pumpAndSettle();

    expect(savedLanguageCode, equals('ja'));
    expect(find.text('同期成功！[情報通信研究機構 (NICT)] (+250 ms)'), findsOneWidget);
    expect(find.text('エミュレーター開始'), findsOneWidget);
    expect(find.text('60秒タイムデータフレーム'), findsOneWidget);
    expect(find.text('送信周波数:'), findsOneWidget);

    // Verify Japanese dialog strings.
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('NTPサーバー管理'), findsOneWidget);
    expect(find.text('カスタムサーバーはまだありません。'), findsOneWidget);
    await tester.tap(find.text('閉じる'));
    await tester.pumpAndSettle();

    // Switch back to System default (clears saved preference).
    await tester.tap(find.byIcon(Icons.language));
    await tester.pumpAndSettle();
    await tester.tap(find.text('システム設定'));
    await tester.pumpAndSettle();
    expect(savedLanguageCode, isNull);
  });
}
