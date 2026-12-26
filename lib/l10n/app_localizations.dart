// lib/l10n/app_localizations.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../jjy_time_service.dart';

class AppLocalizations {
  final Locale locale;

  const AppLocalizations(this.locale);

  static const List<Locale> supportedLocales = [
    Locale('ko'),
    Locale('en'),
    Locale('ja'),
  ];

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = [
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('ko'));
  }

  static Locale resolveLocale(
    Locale? deviceLocale,
    Iterable<Locale> supported,
  ) {
    if (deviceLocale != null) {
      for (final candidate in supported) {
        if (candidate.languageCode == deviceLocale.languageCode) {
          return candidate;
        }
      }
    }
    return const Locale('ko');
  }

  static Locale resolveLocaleList(
    List<Locale>? deviceLocales,
    Iterable<Locale> supported,
  ) {
    if (deviceLocales != null) {
      for (final deviceLocale in deviceLocales) {
        for (final candidate in supported) {
          if (candidate.languageCode == deviceLocale.languageCode) {
            return candidate;
          }
        }
      }
    }
    return const Locale('ko');
  }

  String get _lang {
    switch (locale.languageCode) {
      case 'en':
        return 'en';
      case 'ja':
        return 'ja';
      default:
        return 'ko';
    }
  }

  String _pick({required String ko, required String en, required String ja}) {
    switch (_lang) {
      case 'en':
        return en;
      case 'ja':
        return ja;
      default:
        return ko;
    }
  }

  String get appTitle => 'JJY Atomic Sync Emulator';
  String get appBarTitle => 'JJY Protocol Sync Emulator';

  String get languageMenuTooltip => _pick(
        ko: '언어 설정',
        en: 'Language',
        ja: '言語設定',
      );
  String get languageSystem => _pick(
        ko: '시스템 기본값',
        en: 'System default',
        ja: 'システム設定',
      );
  String get languageKorean => '한국어';
  String get languageEnglish => 'English';
  String get languageJapanese => '日本語';

  String get streamSecondLabel => _pick(
        ko: 'STREAM SECOND',
        en: 'STREAM SECOND',
        ja: '送信秒',
      );
  String get pulseTypeLabel => _pick(
        ko: 'PULSE TYPE',
        en: 'PULSE TYPE',
        ja: 'パルス種別',
      );
  String get frameMatrixTitle => _pick(
        ko: '60-SEC TIME DATA FRAME MATRIX',
        en: '60-SEC TIME DATA FRAME MATRIX',
        ja: '60秒タイムデータフレーム',
      );
  String get serverSelectionLabel => _pick(
        ko: 'RTC TIME SERVER SELECTION:',
        en: 'RTC TIME SERVER SELECTION:',
        ja: 'RTC タイムサーバー選択:',
      );
  String get frequencyLabel => _pick(
        ko: 'TRANSMITTER FREQUENCY:',
        en: 'TRANSMITTER FREQUENCY:',
        ja: '送信周波数:',
      );
  String get startEmulator => _pick(
        ko: 'START EMULATOR',
        en: 'START EMULATOR',
        ja: 'エミュレーター開始',
      );
  String get stopEmulator => _pick(
        ko: 'STOP EMULATOR',
        en: 'STOP EMULATOR',
        ja: 'エミュレーター停止',
      );
  String get wakelockActive => _pick(
        ko: '송출 중 화면 꺼짐 방지 유지 중',
        en: 'Keeping screen awake during transmission',
        ja: '送信中は画面消灯を防止中',
      );

  String get manageServersTooltip => _pick(
        ko: '서버 추가 / 관리',
        en: 'Add / Manage servers',
        ja: 'サーバーの追加・管理',
      );
  String get syncNowTooltip => _pick(
        ko: '지금 동기화',
        en: 'Sync now',
        ja: '今すぐ同期',
      );

  String get syncStatusIdle => _pick(
        ko: 'NTP 서버를 선택하고 동기화하세요.',
        en: 'Select an NTP server and sync.',
        ja: 'NTPサーバーを選択して同期してください。',
      );
  String get syncStatusSyncing => _pick(
        ko: '표준시 RTC 서버 동기화 중...',
        en: 'Syncing with RTC NTP server...',
        ja: '標準時 RTC サーバーと同期中...',
      );
  String syncStatusSuccess(String serverName, String signedOffsetMs) => _pick(
        ko: '동기화 성공! [$serverName] ($signedOffsetMs ms)',
        en: 'Synced! [$serverName] ($signedOffsetMs ms)',
        ja: '同期成功！[$serverName] ($signedOffsetMs ms)',
      );
  String get syncStatusFailed => _pick(
        ko: '동기화 실패. 네트워크를 확인하세요.',
        en: 'Sync failed. Please check your network.',
        ja: '同期に失敗しました。ネットワークを確認してください。',
      );
  String get syncStatusServerRemoved => _pick(
        ko: '선택한 사용자 서버가 삭제되었습니다. 다시 동기화하세요.',
        en: 'Selected custom server was removed. Please sync again.',
        ja: '選択したカスタムサーバーを削除しました。再同期してください。',
      );

  String get serverManagerTitle => _pick(
        ko: 'NTP 서버 관리',
        en: 'Manage NTP Servers',
        ja: 'NTPサーバー管理',
      );
  String get serverAddressLabel => _pick(
        ko: '서버 주소 (필수)',
        en: 'Server address (required)',
        ja: 'サーバーアドレス（必須）',
      );
  String get serverAddressHint => _pick(
        ko: '예: time.windows.com',
        en: 'e.g. time.windows.com',
        ja: '例: time.windows.com',
      );
  String get serverNameLabel => _pick(
        ko: '표시 이름 (선택)',
        en: 'Display name (optional)',
        ja: '表示名（任意）',
      );
  String get serverNameHint => _pick(
        ko: '예: 사내 NTP 서버',
        en: 'e.g. Office NTP Server',
        ja: '例: 社内NTPサーバー',
      );
  String get addServerButton => _pick(
        ko: '서버 추가',
        en: 'Add Server',
        ja: 'サーバーを追加',
      );
  String get addedCustomServersTitle => _pick(
        ko: '추가된 사용자 서버',
        en: 'Custom Servers',
        ja: '追加されたカスタムサーバー',
      );
  String get noCustomServersMessage => _pick(
        ko: '아직 추가된 사용자 서버가 없습니다.',
        en: 'No custom servers added yet.',
        ja: 'カスタムサーバーはまだありません。',
      );
  String get deleteTooltip => _pick(
        ko: '삭제',
        en: 'Delete',
        ja: '削除',
      );
  String get closeButton => _pick(
        ko: '닫기',
        en: 'Close',
        ja: '閉じる',
      );

  String addServerErrorMessage(AddServerError error) {
    switch (error) {
      case AddServerError.emptyAddress:
        return _pick(
          ko: '서버 주소를 입력해 주세요.',
          en: 'Please enter a server address.',
          ja: 'サーバーアドレスを入力してください。',
        );
      case AddServerError.hasScheme:
        return _pick(
          ko: 'http:// 등 프로토콜 없이 호스트명만 입력해 주세요.',
          en: 'Enter the hostname only, without a protocol like http://.',
          ja: 'http:// などのプロトコルを除いたホスト名のみ入力してください。',
        );
      case AddServerError.invalidFormat:
        return _pick(
          ko: '올바른 호스트명 또는 IP 주소를 입력해 주세요.',
          en: 'Please enter a valid hostname or IP address.',
          ja: '有効なホスト名またはIPアドレスを入力してください。',
        );
      case AddServerError.duplicate:
        return _pick(
          ko: '이미 등록된 서버 주소입니다.',
          en: 'This server address is already registered.',
          ja: 'このサーバーアドレスは既に登録されています。',
        );
    }
  }

  String serverDisplayName({
    required String address,
    required String fallbackName,
  }) {
    switch (address.toLowerCase()) {
      case 'ntp.nict.jp':
        return _pick(
          ko: '일본 국립정보통신연 (NICT)',
          en: 'NICT Japan (NICT)',
          ja: '情報通信研究機構 (NICT)',
        );
      case 'kr.pool.ntp.org':
        return _pick(
          ko: '한국 표준시 서버 (KR Pool)',
          en: 'Korea Standard Time (KR Pool)',
          ja: '韓国標準時サーバー (KR Pool)',
        );
      case 'time.google.com':
        return _pick(
          ko: '구글 공용 (Google Time)',
          en: 'Google Public (Google Time)',
          ja: 'Google パブリック (Google Time)',
        );
      case 'time.cloudflare.com':
        return _pick(
          ko: '클라우드플레어 (Cloudflare)',
          en: 'Cloudflare (Cloudflare Time)',
          ja: 'Cloudflare (Cloudflare Time)',
        );
      default:
        return fallbackName;
    }
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return AppLocalizations.supportedLocales
        .any((l) => l.languageCode == locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
