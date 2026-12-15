import 'package:flutter/material.dart';

class MarkdownNotePreview extends StatelessWidget {
  const MarkdownNotePreview({required this.markdown, super.key});

  final String markdown;

  @override
  Widget build(BuildContext context) {
    if (markdown.trim().isEmpty) {
      return const Text('Nothing to preview yet.');
    }

    final lines = markdown.split('\n');
    final blocks = <Widget>[];
    var index = 0;
    while (index < lines.length) {
      final line = lines[index];
      if (line.trim().isEmpty) {
        index++;
        continue;
      }

      if (_isCodeFence(line)) {
        final blockStart = index;
        final codeLines = <String>[];
        index++;
        while (index < lines.length && !_isCodeFence(lines[index])) {
          codeLines.add(lines[index]);
          index++;
        }
        if (index < lines.length) {
          index++;
        }
        blocks.add(
          Container(
            key: ValueKey('markdown-code-block-$blockStart'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(4),
            ),
            child: SelectableText(
              codeLines.join('\n'),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        );
        continue;
      }

      final checklistMatch = _checklistPattern.firstMatch(line);
      if (checklistMatch != null) {
        final isChecked = checklistMatch.group(1)!.toLowerCase() == 'x';
        blocks.add(
          Row(
            key: ValueKey('markdown-checklist-item-$index'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: isChecked, onChanged: null),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text.rich(_inlineMarkdown(checklistMatch.group(2)!)),
                ),
              ),
            ],
          ),
        );
        index++;
        continue;
      }

      final paragraphLines = <String>[line.trim()];
      index++;
      while (index < lines.length &&
          lines[index].trim().isNotEmpty &&
          !_isCodeFence(lines[index]) &&
          !_checklistPattern.hasMatch(lines[index])) {
        paragraphLines.add(lines[index].trim());
        index++;
      }
      blocks.add(Text.rich(_inlineMarkdown(paragraphLines.join(' '))));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var blockIndex = 0; blockIndex < blocks.length; blockIndex++) ...[
          if (blockIndex > 0) const SizedBox(height: 8),
          blocks[blockIndex],
        ],
      ],
    );
  }

  static final _checklistPattern = RegExp(r'^\s*[-*+]\s+\[([ xX])\]\s+(.*)$');

  static bool _isCodeFence(String line) => line.trimLeft().startsWith('```');

  static TextSpan _inlineMarkdown(String text) {
    final spans = <InlineSpan>[];
    final matches = RegExp(r'\*\*(.+?)\*\*').allMatches(text);
    var offset = 0;
    for (final match in matches) {
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(1),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      );
      offset = match.end;
    }
    if (offset < text.length || spans.isEmpty) {
      spans.add(TextSpan(text: text.substring(offset)));
    }
    return TextSpan(children: spans);
  }
}
