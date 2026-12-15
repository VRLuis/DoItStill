import 'package:do_right_now/features/tasks/markdown_note_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders Markdown inline and fades its syntax markers', (
    tester,
  ) async {
    final controller = MarkdownNoteEditingController(
      text: '# Heading\nA **bold** line',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextField(controller: controller)),
      ),
    );

    final renderedText = controller.buildTextSpan(
      context: tester.element(find.byType(TextField)),
      style: const TextStyle(fontSize: 16, color: Colors.black),
      withComposing: false,
    );
    final spans = renderedText.children!.cast<TextSpan>();
    final headingMarker = spans.firstWhere((span) => span.text == '# ');
    final heading = spans.firstWhere((span) => span.text == 'Heading');
    final boldMarker = spans.firstWhere((span) => span.text == '**');
    final boldText = spans.firstWhere((span) => span.text == 'bold');

    expect(renderedText.toPlainText(), '# Heading\nA **bold** line');
    expect(headingMarker.style!.color!.a, 0.3);
    expect(heading.style!.fontSize, greaterThan(16));
    expect(heading.style!.fontWeight, FontWeight.w700);
    expect(boldMarker.style!.color!.a, 0.3);
    expect(boldText.style!.fontWeight, FontWeight.bold);
  });
}
