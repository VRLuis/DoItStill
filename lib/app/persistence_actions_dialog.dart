import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../features/persistence/local_database.dart';
import '../presentation/persistence_error_presenter.dart';

Future<void> showPersistenceActionsDialog({
  required BuildContext context,
  required LocalDatabase localDatabase,
  required Database? database,
  required DatabaseRecoveryRequired? recoveryRequired,
  required Future<void> Function()? onRecoveryComplete,
  FutureOr<void> Function()? onDataChanged,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) => PersistenceActionsDialog(
    parentContext: context,
    localDatabase: localDatabase,
    database: database,
    recoveryRequired: recoveryRequired,
    onRecoveryComplete: onRecoveryComplete,
    onDataChanged: onDataChanged,
  ),
);

class PersistenceActionsDialog extends StatefulWidget {
  const PersistenceActionsDialog({
    required this.parentContext,
    required this.localDatabase,
    required this.database,
    required this.recoveryRequired,
    required this.onRecoveryComplete,
    this.onDataChanged,
    super.key,
  });

  final BuildContext parentContext;
  final LocalDatabase localDatabase;
  final Database? database;
  final DatabaseRecoveryRequired? recoveryRequired;
  final Future<void> Function()? onRecoveryComplete;
  final FutureOr<void> Function()? onDataChanged;

  @override
  State<PersistenceActionsDialog> createState() =>
      _PersistenceActionsDialogState();
}

class _PersistenceActionsDialogState extends State<PersistenceActionsDialog> {
  bool _isWorking = false;

  bool get _isRecovering =>
      widget.database == null && widget.recoveryRequired != null;

  Future<void> _runAction(String action) async {
    final title = switch (action) {
      'backup' => 'Create local backup',
      'restore' => 'Restore local backup',
      'export' => 'Export data as JSON',
      'import' => 'Import data from JSON',
      'recoverable' => 'Export recoverable data',
      _ => throw ArgumentError.value(action, 'action'),
    };
    final source = action == 'restore' || action == 'import';
    final path = await _requestPath(title, source: source);
    if (path == null || path.trim().isEmpty || !mounted) {
      return;
    }

    if (!_isRecovering && (action == 'restore' || action == 'import')) {
      final confirmed = await _confirmReplacement();
      if (!confirmed || !mounted) {
        return;
      }
    }

    setState(() => _isWorking = true);
    try {
      switch (action) {
        case 'backup':
          await widget.localDatabase.createBackup(widget.database!, path);
          break;
        case 'restore':
          await widget.localDatabase.restoreBackup(
            path,
            database: widget.database,
          );
          await widget.onDataChanged?.call();
          break;
        case 'export':
          await widget.localDatabase.exportJson(widget.database!, path);
          break;
        case 'import':
          await widget.localDatabase.importJson(
            path,
            database: widget.database,
          );
          await widget.onDataChanged?.call();
          break;
        case 'recoverable':
          await widget.localDatabase.exportRecoverableData(
            widget.recoveryRequired!.damagedDatabasePath,
            path,
            preservedDatabasePath:
                widget.recoveryRequired!.preservedDatabasePath,
          );
          break;
      }

      if (_isRecovering && (action == 'restore' || action == 'import')) {
        await widget.onRecoveryComplete?.call();
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      if (widget.parentContext.mounted) {
        showPersistenceError(
          widget.parentContext,
          action == 'recoverable'
              ? 'Recoverable data was exported. The damaged database remains preserved.'
              : 'Local data operation completed.',
        );
      }
    } on PersistenceException catch (error) {
      if (widget.parentContext.mounted) {
        showPersistenceError(widget.parentContext, error.userMessage);
      }
    } finally {
      if (mounted) {
        setState(() => _isWorking = false);
      }
    }
  }

  Future<String?> _requestPath(String title, {required bool source}) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: source ? 'Source file path' : 'Destination file path',
            helperText: 'Enter the full path to a file on this computer.',
          ),
          onSubmitted: (path) => Navigator.of(dialogContext).pop(path.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Continue'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<bool> _confirmReplacement() async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Replace local data?'),
          content: const Text(
            'This replaces the current tasks, notes, metadata, and session '
            'records. This action cannot be undone unless you have a backup.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Replace data'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final recovery = widget.recoveryRequired;
    return AlertDialog(
      title: Text(_isRecovering ? 'Recover local data' : 'Local data'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isRecovering) ...[
              Text(recovery!.userMessage),
              const SizedBox(height: 8),
              Text('Preserved copy: ${recovery.preservedDatabasePath}'),
              const SizedBox(height: 16),
              _actionButton('restore', 'Restore a known-good backup'),
              _actionButton('import', 'Restore from a JSON export'),
              _actionButton('recoverable', 'Export recoverable data'),
            ] else if (widget.database != null) ...[
              const Text(
                'Backups and JSON exports are saved to a path you choose. '
                'Restoring or importing replaces the current local data.',
              ),
              const SizedBox(height: 16),
              _actionButton('backup', 'Create local backup'),
              _actionButton('restore', 'Restore local backup'),
              _actionButton('export', 'Export data as JSON'),
              _actionButton('import', 'Import data from JSON'),
            ],
            if (_isWorking) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isWorking ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _actionButton(String action, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: _isWorking ? null : () => _runAction(action),
        child: Text(label),
      ),
    ),
  );
}
