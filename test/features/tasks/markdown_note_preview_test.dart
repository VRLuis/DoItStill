import 'package:do_right_now/features/tasks/markdown_note_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders checklists, bold text, and fenced code blocks', (
    tester,
  ) async {
    const markdown =
        '- [ ] Review **release**\n- [x] Ship\n\n```dart\nprint(\'done\');\n```';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MarkdownNotePreview(markdown: markdown)),
      ),
    );

    final checklistItems = tester.widgetList<Checkbox>(find.byType(Checkbox));
    expect(checklistItems.map((item) => item.value), [false, true]);

    final firstChecklistItem = find.byKey(
      const ValueKey('markdown-checklist-item-0'),
    );
    final checklistText = tester.widget<Text>(
      find.descendant(of: firstChecklistItem, matching: find.byType(Text)),
    );
    final textSpan = checklistText.textSpan! as TextSpan;
    expect(textSpan.toPlainText(), 'Review release');
    expect(
      textSpan.children!.whereType<TextSpan>().any(
        (span) => span.style?.fontWeight == FontWeight.bold,
      ),
      isTrue,
    );

    final codeBlock = tester.widget<SelectableText>(
      find.byType(SelectableText),
    );
    expect(codeBlock.data, "print('done');");
    expect(codeBlock.style?.fontFamily, 'monospace');
  });

  testWidgets('shows an empty state for an empty note', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MarkdownNotePreview(markdown: '  \n')),
      ),
    );

    expect(find.text('Nothing to preview yet.'), findsOneWidget);
  });

  testWidgets('renders headings, bullets, and inline Markdown styles', (
    tester,
  ) async {
    const markdown =
        '# Focus notes\n- Keep *small* changes in [[Tasks]] with `clear.md` #work';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MarkdownNotePreview(markdown: markdown)),
      ),
    );

    expect(find.text('Focus notes'), findsOneWidget);
    final bullet = find.byKey(const ValueKey('markdown-bullet-item-1'));
    expect(bullet, findsOneWidget);
    final bulletText = tester.widget<Text>(
      find.descendant(of: bullet, matching: find.byType(Text)),
    );
    final textSpan = bulletText.textSpan! as TextSpan;
    expect(
      textSpan.toPlainText(),
      'Keep small changes in Tasks with clear.md #work',
    );
    final inlineStyles = textSpan.children!.whereType<TextSpan>();
    expect(
      inlineStyles.any((span) => span.style?.fontStyle == FontStyle.italic),
      isTrue,
    );
    expect(
      inlineStyles.any(
        (span) => span.style?.decoration == TextDecoration.underline,
      ),
      isTrue,
    );
  });
}
