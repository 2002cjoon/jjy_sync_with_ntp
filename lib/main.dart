// lib/main.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/app_localizations.dart';
import 'screens/emulator_screen.dart';

typedef LanguageCodeLoader = Future<String?> Function();
typedef LanguageCodeSaver = Future<bool> Function(String? languageCode);

void main() {
  runApp(const JJYEmulatorApp());
}

class JJYEmulatorApp extends StatefulWidget {
  static const String languageStorageKey = 'app_language_code';

  final Locale? initialLocale;
  final LanguageCodeLoader? languageCodeLoader;
  final LanguageCodeSaver? languageCodeSaver;
  final Widget Function(
    BuildContext context,
    Locale? selectedLocale,
    ValueChanged<Locale?> onLocaleChanged,
  )? homeBuilder;

  const JJYEmulatorApp({
    super.key,
    this.initialLocale,
    this.languageCodeLoader,
    this.languageCodeSaver,
    this.homeBuilder,
  });

  @override
  State<JJYEmulatorApp> createState() => _JJYEmulatorAppState();
}

class _JJYEmulatorAppState extends State<JJYEmulatorApp> {
  Locale? _selectedLocale;

  @override
  void initState() {
    super.initState();
    _selectedLocale = widget.initialLocale;
    unawaited(_loadLanguagePreference());
  }

  Future<String?> _defaultLoadLanguageCode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(JJYEmulatorApp.languageStorageKey);
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> _defaultSaveLanguageCode(String? code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (code == null) {
        return await prefs.remove(JJYEmulatorApp.languageStorageKey);
      }
      return await prefs.setString(JJYEmulatorApp.languageStorageKey, code);
    } on MissingPluginException {
      return false;
    }
  }

  bool _isSupportedCode(String? code) {
    return code != null &&
        AppLocalizations.supportedLocales.any((l) => l.languageCode == code);
  }

  Future<void> _loadLanguagePreference() async {
    final loader = widget.languageCodeLoader ?? _defaultLoadLanguageCode;
    final savedCode = await loader();
    if (!mounted || !_isSupportedCode(savedCode)) return;
    setState(() {
      _selectedLocale = Locale(savedCode!);
    });
  }

  void _updateLocale(Locale? locale) {
    setState(() {
      _selectedLocale = locale;
    });
    final saver = widget.languageCodeSaver ?? _defaultSaveLanguageCode;
    unawaited(saver(locale?.languageCode));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      locale: _selectedLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      localeListResolutionCallback: (locales, supported) {
        return AppLocalizations.resolveLocaleList(locales, supported);
      },
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF121212),
        colorScheme: const ColorScheme.dark(
          primary: Colors.blueAccent,
          secondary: Colors.greenAccent,
        ),
      ),
      home: widget.homeBuilder != null
          ? widget.homeBuilder!(context, _selectedLocale, _updateLocale)
          : EmulatorScreen(
              selectedLocale: _selectedLocale,
              onLocaleChanged: _updateLocale,
            ),
    );
  }
}