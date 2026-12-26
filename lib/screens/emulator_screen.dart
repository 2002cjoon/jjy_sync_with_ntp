// lib/screens/emulator_screen.dart
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../jjy_time_service.dart';
import '../l10n/app_localizations.dart';
import '../services/jjy_audio_engine.dart';
import '../widgets/jjy_visualizer.dart';
import '../widgets/server_manager_dialog.dart';
import '../widgets/telemetry_card.dart';

enum _SyncStatus {
  idle,
  syncing,
  success,
  failed,
  serverRemoved,
}

class EmulatorScreen extends StatefulWidget {
  final JJYTimeService? timeService;
  final WebViewController? webViewController;
  final bool autoSyncOnInit;
  final Future<void> Function(bool enabled)? onWakelockChanged;
  final Locale? selectedLocale;
  final ValueChanged<Locale?>? onLocaleChanged;

  const EmulatorScreen({
    super.key,
    this.timeService,
    this.webViewController,
    this.autoSyncOnInit = true,
    this.onWakelockChanged,
    this.selectedLocale,
    this.onLocaleChanged,
  });

  @override
  State<EmulatorScreen> createState() => _EmulatorScreenState();
}

class _EmulatorScreenState extends State<EmulatorScreen> {
  late final JJYTimeService _timeService;
  late final WebViewController _webViewController;

  int _selectedServerIndex = 0;
  bool _isSyncingNetwork = false;
  _SyncStatus _syncStatus = _SyncStatus.idle;
  bool _isTransmitting = false;
  int _selectedFrequency = 60;
  int _currentSecond = 0;
  String _currentPulseType = "-";
  List<dynamic> _currentFrameData = List.filled(60, "0");
  String _digitalClockDisplay = "00:00:00";
  Timer? _localClockTimer;

  @override
  void initState() {
    super.initState();
    _timeService = widget.timeService ?? JJYTimeService();
    _digitalClockDisplay = _timeService.getFormattedTrueTime();
    _startDisplayClock();
    _initWebViewController();
    unawaited(_loadCustomServersAndSync());
  }

  Future<void> _loadCustomServersAndSync() async {
    await _timeService.loadCustomServers();
    if (!mounted) return;
    setState(() {
      _selectedServerIndex = _selectedServerIndex.clamp(0, _timeService.ntpServers.length - 1);
    });
    if (widget.autoSyncOnInit) {
      await _triggerNtpSync();
    }
  }

  void _initWebViewController() {
    _webViewController = (widget.webViewController ?? WebViewController())
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'JJYChannel',
        onMessageReceived: (message) {
          try {
            final parsed = jsonDecode(message.message);
            if (!mounted) return;
            setState(() {
              _currentSecond = parsed['second'];
              _currentPulseType = parsed['pulseType'];
              _currentFrameData = parsed['fullFrame'];
              _digitalClockDisplay = _timeService.getFormattedTrueTime();
            });
            _startDisplayClock();
          } catch (_) {}
        },
      )
      ..loadHtmlString(JJYAudioEngine.htmlSource);
  }

  void _startDisplayClock() {
    _localClockTimer?.cancel();
    final delay = _timeService.timeUntilNextSecond();
    _localClockTimer = Timer(delay, () {
      if (!mounted) return;
      final formatted = _timeService.getFormattedTrueTime();
      if (formatted != _digitalClockDisplay) {
        setState(() {
          _digitalClockDisplay = formatted;
        });
      }
      _startDisplayClock();
    });
  }

  Future<void> _triggerNtpSync() async {
    setState(() {
      _isSyncingNetwork = true;
      _syncStatus = _SyncStatus.syncing;
    });

    bool success = await _timeService.synchronizeWithSpecificServer(_selectedServerIndex);
    if (!mounted) return;

    setState(() {
      _isSyncingNetwork = false;
      _digitalClockDisplay = _timeService.getFormattedTrueTime();
      _syncStatus = success ? _SyncStatus.success : _SyncStatus.failed;
    });
    _startDisplayClock();
  }

  String _localizedServerName(AppLocalizations l10n, Map<String, String> server) {
    return l10n.serverDisplayName(
      address: server['address']!,
      fallbackName: server['name']!,
    );
  }

  String _localizedSyncStatus(AppLocalizations l10n) {
    switch (_syncStatus) {
      case _SyncStatus.idle:
        return l10n.syncStatusIdle;
      case _SyncStatus.syncing:
        return l10n.syncStatusSyncing;
      case _SyncStatus.success:
        final offset = _timeService.deviceTimeOffset;
        final sign = offset >= 0 ? '+' : '';
        final activeAddress = _timeService.activeServerAddress ?? '';
        final serverName = l10n.serverDisplayName(
          address: activeAddress,
          fallbackName: _timeService.activeServerName,
        );
        return l10n.syncStatusSuccess(serverName, '$sign$offset');
      case _SyncStatus.failed:
        return l10n.syncStatusFailed;
      case _SyncStatus.serverRemoved:
        return l10n.syncStatusServerRemoved;
    }
  }

  Future<void> _setWakelock(bool enabled) async {
    if (widget.onWakelockChanged != null) {
      await widget.onWakelockChanged!(enabled);
      return;
    }
    try {
      await WakelockPlus.toggle(enable: enabled);
    } on MissingPluginException {
      // Ignored in headless test environments without platform plugin.
    }
  }

  void _toggleTransmission() {
    setState(() {
      _isTransmitting = !_isTransmitting;
      if (!_isTransmitting) {
        _currentSecond = 0;
        _currentPulseType = "-";
        _currentFrameData = List.filled(60, "0");
      }
    });

    unawaited(_setWakelock(_isTransmitting));

    if (_isTransmitting) {
      _webViewController.runJavaScript(
        "startJJY($_selectedFrequency, ${_timeService.deviceTimeOffset});",
      );
    } else {
      _webViewController.runJavaScript("stopJJY();");
    }
  }

  @override
  void dispose() {
    _localClockTimer?.cancel();
    if (_isTransmitting) {
      unawaited(_setWakelock(false));
    }
    super.dispose();
  }

  Widget _buildLanguageMenu(AppLocalizations l10n) {
    final currentValue = widget.selectedLocale?.languageCode ?? 'system';

    PopupMenuItem<String> buildItem(String value, String label) {
      return PopupMenuItem<String>(
        value: value,
        child: Row(
          children: [
            SizedBox(
              width: 20,
              child: currentValue == value
                  ? const Icon(Icons.check, size: 18, color: Colors.greenAccent)
                  : null,
            ),
            const SizedBox(width: 8),
            Text(label),
          ],
        ),
      );
    }

    return PopupMenuButton<String>(
      tooltip: l10n.languageMenuTooltip,
      icon: const Icon(Icons.language),
      onSelected: (value) {
        final onLocaleChanged = widget.onLocaleChanged;
        if (onLocaleChanged == null) return;
        if (value == 'system') {
          onLocaleChanged(null);
        } else {
          onLocaleChanged(Locale(value));
        }
      },
      itemBuilder: (context) => [
        buildItem('system', l10n.languageSystem),
        buildItem('ko', l10n.languageKorean),
        buildItem('en', l10n.languageEnglish),
        buildItem('ja', l10n.languageJapanese),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appBarTitle),
        centerTitle: true,
        actions: widget.onLocaleChanged != null ? [_buildLanguageMenu(l10n)] : null,
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24.0, 10.0, 24.0, 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: JJYSignalVisualizer(isTransmitting: _isTransmitting)),
              const SizedBox(height: 16),
              Text(_digitalClockDisplay, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, fontFamily: 'Courier', letterSpacing: 2)),
              const SizedBox(height: 16),
              _buildServerSelector(l10n),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TelemetryCard(label: l10n.streamSecondLabel, value: "#$_currentSecond"),
                  TelemetryCard(
                    label: l10n.pulseTypeLabel,
                    value: _currentPulseType,
                    valueColor: _currentPulseType == "M" ? Colors.orangeAccent : (_currentPulseType == "1" ? Colors.greenAccent : Colors.blueAccent)
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _buildFrameMatrix(l10n),
              const SizedBox(height: 24),
              _buildFrequencySelector(l10n),
              const SizedBox(height: 24),
              _buildActionButtons(l10n),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrameMatrix(AppLocalizations l10n) {
    return Column(
      children: [
        Text(l10n.frameMatrixTitle, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 10, crossAxisSpacing: 5, mainAxisSpacing: 5),
          itemCount: 60,
          itemBuilder: (context, index) {
            bool isCurrent = _currentSecond == index && _isTransmitting;
            var bitVal = _currentFrameData[index];
            Color cellColor = _isTransmitting
                ? (isCurrent ? Colors.white : (bitVal == 'M' || bitVal.toString().startsWith('P') ? Colors.orange.withAlpha(140) : (bitVal == 1 ? Colors.green.withAlpha(140) : Colors.blue.withAlpha(90))))
                : Colors.white.withAlpha(15);
            return Container(
              decoration: BoxDecoration(color: cellColor, borderRadius: BorderRadius.circular(6), border: isCurrent ? Border.all(color: Colors.greenAccent, width: 2) : null),
              alignment: Alignment.center,
              child: Text(bitVal.toString(), style: TextStyle(fontSize: 11, fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal, color: isCurrent ? Colors.black : Colors.white70)),
            );
          },
        ),
      ],
    );
  }

  Future<void> _openServerManagerDialog() async {
    final addedIndex = await showDialog<int>(
      context: context,
      builder: (context) => ServerManagerDialog(
        timeService: _timeService,
        onServerRemoved: _handleServerRemoved,
      ),
    );
    if (!mounted || addedIndex == null) return;

    setState(() {
      _selectedServerIndex = addedIndex;
    });
    await _triggerNtpSync();
  }

  void _handleServerRemoved(int removedIndex) {
    if (!mounted) return;
    setState(() {
      if (removedIndex == _selectedServerIndex) {
        _selectedServerIndex = 0;
        _digitalClockDisplay = _timeService.getFormattedTrueTime();
        _syncStatus = _SyncStatus.serverRemoved;
      } else if (removedIndex < _selectedServerIndex) {
        _selectedServerIndex--;
      }
      _selectedServerIndex = _selectedServerIndex.clamp(0, _timeService.ntpServers.length - 1);
    });
  }

  Widget _buildServerSelector(AppLocalizations l10n) {
    final servers = _timeService.ntpServers;
    final safeSelectedIndex = _selectedServerIndex.clamp(0, servers.length - 1);

    return Column(
      children: [
        Text(l10n.serverSelectionLabel, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: Colors.white.withAlpha(10), borderRadius: BorderRadius.circular(10)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: safeSelectedIndex,
                    isExpanded: true,
                    dropdownColor: const Color(0xFF1E1E1E),
                    selectedItemBuilder: (context) => List.generate(
                      servers.length,
                      (i) => Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _localizedServerName(l10n, servers[i]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    items: List.generate(servers.length, (i) {
                      final server = servers[i];
                      final displayName = _localizedServerName(l10n, server);
                      final isCustom = _timeService.isCustomServer(i);
                      final showAddressSubtitle = isCustom && displayName != server['address'];
                      return DropdownMenuItem(
                        value: i,
                        child: showAddressSubtitle
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    server['address']!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                  ),
                                ],
                              )
                            : Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                      );
                    }),
                    onChanged: (_isTransmitting || _isSyncingNetwork) ? null : (val) { if (val != null) { setState(() => _selectedServerIndex = val); _triggerNtpSync(); } },
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: BoxDecoration(color: Colors.white.withAlpha(10), borderRadius: BorderRadius.circular(10)),
              child: IconButton(
                tooltip: l10n.manageServersTooltip,
                icon: const Icon(Icons.add),
                onPressed: (_isTransmitting || _isSyncingNetwork) ? null : _openServerManagerDialog,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: BoxDecoration(color: Colors.white.withAlpha(10), borderRadius: BorderRadius.circular(10)),
              child: IconButton(
                tooltip: l10n.syncNowTooltip,
                icon: const Icon(Icons.sync),
                onPressed: (_isTransmitting || _isSyncingNetwork) ? null : _triggerNtpSync,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_isSyncingNetwork) ...[
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                _localizedSyncStatus(l10n),
                style: TextStyle(fontSize: 12, color: _timeService.isSynced ? Colors.greenAccent : Colors.orangeAccent, fontStyle: FontStyle.italic),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFrequencySelector(AppLocalizations l10n) {
    return Column(
      children: [
        Text(l10n.frequencyLabel, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ChoiceChip(label: const Text('JJY 40 kHz'), selected: _selectedFrequency == 40, onSelected: _isTransmitting ? null : (s) => setState(() => _selectedFrequency = 40)),
            const SizedBox(width: 16),
            ChoiceChip(label: const Text('JJY 60 kHz'), selected: _selectedFrequency == 60, onSelected: _isTransmitting ? null : (s) => setState(() => _selectedFrequency = 60)),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButtons(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton(
          onPressed: _toggleTransmission,
          style: ElevatedButton.styleFrom(
            backgroundColor: _isTransmitting ? Colors.redAccent : Colors.blueAccent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(_isTransmitting ? l10n.stopEmulator : l10n.startEmulator, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
        ),
        if (_isTransmitting) ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.screen_lock_portrait, size: 14, color: Colors.greenAccent),
              const SizedBox(width: 6),
              Text(
                l10n.wakelockActive,
                style: const TextStyle(fontSize: 12, color: Colors.greenAccent),
              ),
            ],
          ),
        ],
      ],
    );
  }
}