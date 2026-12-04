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
  testWidgets('EmulatorScreen renders controls and passes NTP offset to startJJY', (
    WidgetTester tester,
  ) async {
    final fakeWebView = FakeWebViewController();
    final baseTime = DateTime(2026, 12, 5, 14, 30, 5);
    final timeService = JJYTimeService.forTesting(
      clockProvider: () => baseTime,
      ntpFetcher: ({required lookUpAddress, required timeout}) async {
        return baseTime.add(const Duration(milliseconds: 1500));
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: EmulatorScreen(
          timeService: timeService,
          webViewController: fakeWebView,
        ),
      ),
    );

    expect(find.text('JJY Protocol Sync Emulator'), findsOneWidget);
    expect(find.text('14:30:05'), findsOneWidget);
    expect(find.text('START EMULATOR'), findsOneWidget);
    expect(find.text('JJY 40 kHz'), findsOneWidget);
    expect(find.text('JJY 60 kHz'), findsOneWidget);
    expect(fakeWebView.loadedHtml, isNotNull);
    expect(fakeWebView.channels.containsKey('JJYChannel'), isTrue);

    // Select another NTP server to trigger sync with +1500 ms offset.
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('구글 공용 (Google Time)').last);
    await tester.pumpAndSettle();

    expect(timeService.isSynced, isTrue);
    expect(timeService.deviceTimeOffset, equals(1500));
    expect(find.text('14:30:06'), findsOneWidget);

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
    expect(find.text('STOP EMULATOR'), findsOneWidget);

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

    // Stop transmission.
    final stopButton = find.text('STOP EMULATOR');
    await tester.ensureVisible(stopButton);
    await tester.tap(stopButton);
    await tester.pump();

    expect(fakeWebView.executedScripts, contains('stopJJY();'));
    expect(find.text('START EMULATOR'), findsOneWidget);
  });
}
