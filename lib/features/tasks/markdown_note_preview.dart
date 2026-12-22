import 'package:flutter/material.dart';

class MarkdownNotePreview extends StatelessWidget {
  const MarkdownNotePreview({
    required this.markdown,
    this.onToggleChecklist,
    super.key,
  });

  final String markdown;
  final ValueChanged<int>? onToggleChecklist;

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
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              codeLines.join('\n'),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontFamily: 'monospace', height: 1.55),
            ),
          ),
        );
        continue;
      }

      final headingMatch = _headingPattern.firstMatch(line);
      if (headingMatch != null) {
        final fontSize = switch (headingMatch.group(1)!.length) {
          1 => 26.0,
          2 => 21.0,
          3 => 18.0,
          _ => 16.0,
        };
        blocks.add(
          Text.rich(
            _inlineMarkdown(context, headingMatch.group(2)!),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontSize: fontSize, fontWeight: FontWeight.w700),
          ),
        );
        index++;
        continue;
      }

      final checklistMatch = _checklistPattern.firstMatch(line);
      if (checklistMatch != null) {
        final checklistLineIndex = index;
        final isChecked = checklistMatch.group(1)!.toLowerCase() == 'x';
        blocks.add(
          Row(
            key: ValueKey('markdown-checklist-item-$index'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label: 'Checklist item: ${checklistMatch.group(2)}',
                child: Checkbox(
                  value: isChecked,
                  onChanged: onToggleChecklist == null
                      ? null
                      : (_) => onToggleChecklist!(checklistLineIndex),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text.rich(
                    _inlineMarkdown(context, checklistMatch.group(2)!),
                    style: isChecked
                        ? TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            decoration: TextDecoration.lineThrough,
                          )
                        : null,
                  ),
                ),
              ),
            ],
          ),
        );
        index++;
        continue;
      }

      final bulletMatch = _bulletListPattern.firstMatch(line);
      if (bulletMatch != null) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Row(
              key: ValueKey('markdown-bullet-item-$index'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 8, right: 10),
                  child: Icon(Icons.circle, size: 5),
                ),
                Expanded(
                  child: Text.rich(
                    _inlineMarkdown(context, bulletMatch.group(1)!),
                  ),
                ),
              ],
            ),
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
          !_headingPattern.hasMatch(lines[index]) &&
          !_checklistPattern.hasMatch(lines[index]) &&
          !_bulletListPattern.hasMatch(lines[index])) {
        paragraphLines.add(lines[index].trim());
        index++;
      }
      blocks.add(Text.rich(_inlineMarkdown(context, paragraphLines.join(' '))));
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

  static final _headingPattern = RegExp(r'^\s{0,3}(#{1,6})\s+(.+)$');

  static final _bulletListPattern = RegExp(r'^\s*[-*+]\s+(?!\[[ xX]\]\s)(.*)$');

  static bool _isCodeFence(String line) => line.trimLeft().startsWith('```');

  static TextSpan _inlineMarkdown(BuildContext context, String text) {
    final spans = <InlineSpan>[];
    final colorScheme = Theme.of(context).colorScheme;
    final matches = RegExp(
      r'\*\*(.+?)\*\*|\*([^*]+?)\*|`([^`]+)`|\[\[([^\]]+)\]\]|(#[A-Za-z0-9_-]+)',
    ).allMatches(text);
    var offset = 0;
    for (final match in matches) {
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: match.group(3),
            style: TextStyle(
              fontFamily: 'monospace',
              color: colorScheme.onSurface,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          ),
        );
      } else if (match.group(4) != null) {
        spans.add(
          TextSpan(
            text: match.group(4),
            style: TextStyle(
              color: colorScheme.primary,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: match.group(5),
            style: TextStyle(
              color: colorScheme.secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      }
      offset = match.end;
    }
    if (offset < text.length || spans.isEmpty) {
      spans.add(TextSpan(text: text.substring(offset)));
    }
    return TextSpan(children: spans);
  }
}
