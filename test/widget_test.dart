import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jjy_sync_with_ntp/jjy_time_service.dart';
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
}
