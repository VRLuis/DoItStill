import 'package:flutter/material.dart';

import 'markdown_note_preview.dart';

enum _MarkdownEditorMode { write, split, preview }

class MarkdownNoteEditorView extends StatefulWidget {
  const MarkdownNoteEditorView({
    required this.controller,
    required this.focusNode,
    required this.noteSaveStatus,
    required this.hasNoteSaveError,
    required this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String noteSaveStatus;
  final bool hasNoteSaveError;
  final VoidCallback onChanged;

  @override
  State<MarkdownNoteEditorView> createState() => _MarkdownNoteEditorViewState();
}

class _MarkdownNoteEditorViewState extends State<MarkdownNoteEditorView> {
  static const _paneContentPadding = EdgeInsets.symmetric(
    horizontal: 20,
    vertical: 16,
  );

  _MarkdownEditorMode _mode = _MarkdownEditorMode.split;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final colorScheme = Theme.of(context).colorScheme;
      return SizedBox(
        height: constraints.maxWidth >= 760 ? 480 : 360,
        child: Container(
          key: const Key('task-note-canvas'),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colorScheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: Theme.of(context).brightness == Brightness.dark
                      ? 0.12
                      : 0.035,
                ),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildToolbar(context),
              Divider(height: 1, color: colorScheme.outlineVariant),
              Expanded(child: _buildEditorBody(context, constraints.maxWidth)),
              Divider(height: 1, color: colorScheme.outlineVariant),
              _buildFooter(context),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildToolbar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      color: colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) => Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 4,
          children: [
            Wrap(
              spacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _formatButton(
                  key: const Key('note-format-heading'),
                  tooltip: 'Heading (H2)',
                  icon: const Text(
                    'H2',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  prefix: '## ',
                  placeholder: 'Heading',
                ),
                _formatButton(
                  key: const Key('note-format-bold'),
                  tooltip: 'Bold',
                  icon: const Icon(Icons.format_bold_rounded),
                  prefix: '**',
                  suffix: '**',
                  placeholder: 'bold text',
                ),
                _formatButton(
                  key: const Key('note-format-italic'),
                  tooltip: 'Italic',
                  icon: const Icon(Icons.format_italic_rounded),
                  prefix: '*',
                  suffix: '*',
                  placeholder: 'italic text',
                ),
                _formatButton(
                  key: const Key('note-format-checklist'),
                  tooltip: 'Checklist item',
                  icon: const Icon(Icons.checklist_rounded),
                  prefix: '- [ ] ',
                  placeholder: 'New task item',
                ),
                _formatButton(
                  key: const Key('note-format-wikilink'),
                  tooltip: 'Obsidian wikilink',
                  icon: const Icon(Icons.link_rounded),
                  prefix: '[[',
                  suffix: ']]',
                  placeholder: 'Note name',
                ),
                _formatButton(
                  key: const Key('note-format-code'),
                  tooltip: 'Code block',
                  icon: const Icon(Icons.code_rounded),
                  prefix: '\n```md\n',
                  suffix: '\n```\n',
                  placeholder: 'code here',
                ),
              ],
            ),
            SegmentedButton<_MarkdownEditorMode>(
              key: const Key('note-editor-mode-switch'),
              segments: const [
                ButtonSegment(
                  value: _MarkdownEditorMode.write,
                  label: Text('Write'),
                ),
                ButtonSegment(
                  value: _MarkdownEditorMode.split,
                  label: Text('Split'),
                ),
                ButtonSegment(
                  value: _MarkdownEditorMode.preview,
                  label: Text('Preview'),
                ),
              ],
              selected: {_mode},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                setState(() => _mode = selection.single);
              },
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                ),
                textStyle: const WidgetStatePropertyAll(
                  TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formatButton({
    required Key key,
    required String tooltip,
    required Widget icon,
    required String prefix,
    String suffix = '',
    required String placeholder,
  }) => IconButton(
    key: key,
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
    padding: const EdgeInsets.all(7),
    onPressed: () => _insertSyntax(prefix, suffix, placeholder),
    icon: icon,
  );

  void _insertSyntax(String prefix, String suffix, String placeholder) {
    final controller = widget.controller;
    final text = controller.text;
    final selection = controller.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : start;
    final selectedText = text.substring(start, end);
    final insertedText = selectedText.isEmpty ? placeholder : selectedText;
    final replacement = '$prefix$insertedText$suffix';
    final updatedText = text.replaceRange(start, end, replacement);
    final innerStart = start + prefix.length;

    controller.value = TextEditingValue(
      text: updatedText,
      selection: selectedText.isEmpty
          ? TextSelection.collapsed(offset: start + replacement.length)
          : TextSelection(
              baseOffset: innerStart,
              extentOffset: innerStart + insertedText.length,
            ),
    );
    widget.focusNode.requestFocus();
    widget.onChanged();
    setState(() {});
  }

  void _toggleChecklistLine(int lineIndex) {
    final controller = widget.controller;
    final lines = controller.text.split('\n');
    if (lineIndex < 0 || lineIndex >= lines.length) {
      return;
    }
    final match = RegExp(r'^(\s*[-*+]\s+\[)( |x|X)(\]\s+.*)$')
        .firstMatch(lines[lineIndex]);
    if (match == null) {
      return;
    }

    final isChecked = match.group(2)!.toLowerCase() == 'x';
    lines[lineIndex] =
        '${match.group(1)}${isChecked ? ' ' : 'x'}${match.group(3)}';
    controller.value = TextEditingValue(
      text: lines.join('\n'),
      selection: controller.selection,
    );
    widget.onChanged();
    setState(() {});
  }

  Widget _buildEditorBody(BuildContext context, double width) {
    switch (_mode) {
      case _MarkdownEditorMode.write:
        return _buildEditorPane(context);
      case _MarkdownEditorMode.preview:
        return _buildPreviewPane();
      case _MarkdownEditorMode.split:
        if (width >= 640) {
          return Row(
            children: [
              Expanded(child: _buildEditorPane(context)),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              Expanded(child: _buildPreviewPane()),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: _buildEditorPane(context)),
            Divider(
              height: 1,
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
            Expanded(child: _buildPreviewPane()),
          ],
        );
    }
  }

  Widget _buildEditorPane(BuildContext context) => TextField(
    key: const Key('task-note-field'),
    controller: widget.controller,
    focusNode: widget.focusNode,
    onChanged: (_) => widget.onChanged(),
    onTapOutside: (_) => widget.focusNode.unfocus(),
    expands: true,
    minLines: null,
    maxLines: null,
    textAlignVertical: TextAlignVertical.top,
    keyboardType: TextInputType.multiline,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontFamily: 'monospace', height: 1.65),
    decoration: const InputDecoration(
      border: InputBorder.none,
      hintText: 'Start writing Markdown…',
      contentPadding: _paneContentPadding,
    ),
  );

  Widget _buildPreviewPane() => SingleChildScrollView(
    key: const Key('note-markdown-preview-scroll'),
    padding: _paneContentPadding,
    child: Align(
      alignment: Alignment.topLeft,
      child: MarkdownNotePreview(
        key: const Key('note-markdown-preview'),
        markdown: widget.controller.text,
        onToggleChecklist: _toggleChecklistLine,
      ),
    ),
  );

  Widget _buildFooter(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final markdown = widget.controller.text;
    final trimmedMarkdown = markdown.trim();
    final wordCount = trimmedMarkdown.isEmpty
        ? 0
        : trimmedMarkdown.split(RegExp(r'\s+')).length;
    final lineCount = markdown.isEmpty ? 0 : markdown.split('\n').length;
    return Container(
      color: colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) => Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 4,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _stat(context, '$wordCount words'),
                _separator(context),
                _stat(context, '${markdown.length} chars'),
                _separator(context),
                _stat(context, '$lineCount lines'),
              ],
            ),
            Text(
              widget.noteSaveStatus,
              key: const Key('note-save-status'),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: widget.hasNoteSaveError
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, String value) => Text(
    value,
    style: Theme.of(context).textTheme.labelSmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontFamily: 'monospace',
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _separator(BuildContext context) => Text(
    '·',
    style: Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}
