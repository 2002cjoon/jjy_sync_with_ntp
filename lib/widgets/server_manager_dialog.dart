// lib/widgets/server_manager_dialog.dart
import 'package:flutter/material.dart';
import '../jjy_time_service.dart';
import '../l10n/app_localizations.dart';

class ServerManagerDialog extends StatefulWidget {
  final JJYTimeService timeService;
  final ValueChanged<int> onServerRemoved;

  const ServerManagerDialog({
    super.key,
    required this.timeService,
    required this.onServerRemoved,
  });

  @override
  State<ServerManagerDialog> createState() => _ServerManagerDialogState();
}

class _ServerManagerDialogState extends State<ServerManagerDialog> {
  final _addressController = TextEditingController();
  final _nameController = TextEditingController();
  AddServerError? _addressError;
  bool _isBusy = false;

  @override
  void dispose() {
    _addressController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleAdd() async {
    if (_isBusy) return;

    setState(() {
      _isBusy = true;
      _addressError = null;
    });

    final result = await widget.timeService.addCustomServer(
      name: _nameController.text,
      address: _addressController.text,
    );
    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _isBusy = false;
        _addressError = result.error;
      });
      return;
    }

    Navigator.of(context).pop(result.index);
  }

  Future<void> _handleRemove(int serverIndex) async {
    if (_isBusy) return;

    setState(() => _isBusy = true);
    final removed = await widget.timeService.removeCustomServer(serverIndex);
    if (!mounted) return;

    if (removed) {
      widget.onServerRemoved(serverIndex);
    }
    setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final servers = widget.timeService.ntpServers;
    final defaultCount = widget.timeService.defaultServerCount;
    final hasCustomServers = servers.length > defaultCount;

    return AlertDialog(
      backgroundColor: const Color(0xFF1E1E1E),
      title: Text(l10n.serverManagerTitle),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _addressController,
                autofocus: true,
                enabled: !_isBusy,
                keyboardType: TextInputType.url,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: l10n.serverAddressLabel,
                  hintText: l10n.serverAddressHint,
                  errorText: _addressError != null
                      ? l10n.addServerErrorMessage(_addressError!)
                      : null,
                  errorMaxLines: 2,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (_) {
                  if (_addressError != null) {
                    setState(() => _addressError = null);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _nameController,
                enabled: !_isBusy,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: l10n.serverNameLabel,
                  hintText: l10n.serverNameHint,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _handleAdd(),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isBusy ? null : _handleAdd,
                icon: const Icon(Icons.add),
                label: Text(l10n.addServerButton),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Text(
                l10n.addedCustomServersTitle,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 8),
              if (!hasCustomServers)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    l10n.noCustomServersMessage,
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  ),
                )
              else
                ...List.generate(servers.length - defaultCount, (offset) {
                  final serverIndex = defaultCount + offset;
                  final server = servers[serverIndex];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      server['name']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      server['address']!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                    trailing: IconButton(
                      tooltip: l10n.deleteTooltip,
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                      onPressed: _isBusy ? null : () => _handleRemove(serverIndex),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.closeButton),
        ),
      ],
    );
  }
}
