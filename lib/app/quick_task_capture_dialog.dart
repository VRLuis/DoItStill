import 'package:flutter/material.dart';

class QuickTaskCapture {
  const QuickTaskCapture({required this.title, required this.note});

  final String title;
  final String note;
}

class QuickTaskCaptureDialog extends StatefulWidget {
  const QuickTaskCaptureDialog({super.key});

  @override
  State<QuickTaskCaptureDialog> createState() => _QuickTaskCaptureDialogState();
}

class _QuickTaskCaptureDialogState extends State<QuickTaskCaptureDialog> {
  final _titleController = TextEditingController();
  final _noteController = TextEditingController();
  bool _showTitleError = false;

  @override
  void dispose() {
    _titleController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _showTitleError = true);
      return;
    }
    Navigator.of(context)
        .pop(QuickTaskCapture(title: title, note: _noteController.text));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Quick capture'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _titleController,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Task title',
              errorText: _showTitleError ? 'Enter a task title.' : null,
            ),
            onChanged: (_) {
              if (_showTitleError) {
                setState(() => _showTitleError = false);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteController,
            minLines: 2,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Create task')),
    ],
  );
}
