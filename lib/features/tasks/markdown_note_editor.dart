import 'package:flutter/material.dart';

class MarkdownNoteEditingController extends TextEditingController {
  MarkdownNoteEditingController({super.text});

  static final _headingPattern = RegExp(r'^(\s{0,3}#{1,6}\s+)(.*)$');
  static final _checklistPattern = RegExp(r'^(\s*[-*+]\s+\[[ xX]\]\s+)(.*)$');
  static final _strongPattern = RegExp(r'(\*\*|__)(.+?)\1');
  static final _codeFencePattern = RegExp(r'^\s*```.*$');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final theme = Theme.of(context);
    final baseStyle = style ?? DefaultTextStyle.of(context).style;
    final markerStyle = baseStyle.copyWith(
      color: (baseStyle.color ?? theme.colorScheme.onSurface).withValues(
        alpha: 0.3,
      ),
    );
    final lines = text.split('\n');
    final spans = <InlineSpan>[];
    var inCodeBlock = false;

    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      if (_codeFencePattern.hasMatch(line)) {
        spans.add(TextSpan(text: line, style: markerStyle));
        inCodeBlock = !inCodeBlock;
      } else if (inCodeBlock) {
        spans.add(
          TextSpan(
            text: line,
            style: baseStyle.copyWith(
              fontFamily: 'monospace',
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        );
      } else {
        final headingMatch = _headingPattern.firstMatch(line);
        final checklistMatch = _checklistPattern.firstMatch(line);
        if (headingMatch != null) {
          final headingLevel = headingMatch.group(1)!.trim().length;
          final fontScale = switch (headingLevel) {
            1 => 1.6,
            2 => 1.4,
            3 => 1.25,
            _ => 1.1,
          };
          spans.add(TextSpan(text: headingMatch.group(1), style: markerStyle));
          _appendInlineMarkdown(
            spans,
            headingMatch.group(2)!,
            baseStyle.copyWith(
              fontSize: (baseStyle.fontSize ?? 14) * fontScale,
              fontWeight: FontWeight.w700,
            ),
            markerStyle,
          );
        } else if (checklistMatch != null) {
          spans.add(
            TextSpan(text: checklistMatch.group(1), style: markerStyle),
          );
          _appendInlineMarkdown(
            spans,
            checklistMatch.group(2)!,
            baseStyle,
            markerStyle,
          );
        } else {
          _appendInlineMarkdown(spans, line, baseStyle, markerStyle);
        }
      }

      if (index < lines.length - 1) {
        spans.add(TextSpan(text: '\n', style: baseStyle));
      }
    }

    final composing = value.composing;
    final visibleSpans =
        withComposing && composing.isValid && !composing.isCollapsed
        ? _withComposingUnderline(spans, composing)
        : spans;
    return TextSpan(style: baseStyle, children: visibleSpans);
  }

  static List<InlineSpan> _withComposingUnderline(
    List<InlineSpan> spans,
    TextRange composing,
  ) {
    final result = <InlineSpan>[];
    var offset = 0;
    for (final span in spans.cast<TextSpan>()) {
      final spanText = span.text ?? '';
      final spanEnd = offset + spanText.length;
      final composingStart = composing.start.clamp(offset, spanEnd);
      final composingEnd = composing.end.clamp(offset, spanEnd);
      if (composingStart > offset) {
        result.add(
          TextSpan(
            text: spanText.substring(0, composingStart - offset),
            style: span.style,
          ),
        );
      }
      if (composingEnd > composingStart) {
        final currentStyle = span.style ?? const TextStyle();
        result.add(
          TextSpan(
            text: spanText.substring(
              composingStart - offset,
              composingEnd - offset,
            ),
            style: currentStyle.copyWith(
              decoration: TextDecoration.combine([
                if (currentStyle.decoration != null) currentStyle.decoration!,
                TextDecoration.underline,
              ]),
            ),
          ),
        );
      }
      if (spanEnd > composingEnd) {
        result.add(
          TextSpan(
            text: spanText.substring(composingEnd - offset),
            style: span.style,
          ),
        );
      }
      offset = spanEnd;
    }
    return result;
  }

  static void _appendInlineMarkdown(
    List<InlineSpan> spans,
    String line,
    TextStyle baseStyle,
    TextStyle markerStyle,
  ) {
    var offset = 0;
    for (final match in _strongPattern.allMatches(line)) {
      if (match.start > offset) {
        spans.add(
          TextSpan(text: line.substring(offset, match.start), style: baseStyle),
        );
      }
      spans.add(TextSpan(text: match.group(1), style: markerStyle));
      spans.add(
        TextSpan(
          text: match.group(2),
          style: baseStyle.copyWith(fontWeight: FontWeight.bold),
        ),
      );
      spans.add(TextSpan(text: match.group(1), style: markerStyle));
      offset = match.end;
    }
    if (offset < line.length || line.isEmpty) {
      spans.add(TextSpan(text: line.substring(offset), style: baseStyle));
    }
  }
}
