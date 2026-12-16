import 'package:do_right_now/features/tasks/task_repository.dart';
import 'package:do_right_now/features/tasks/task_title_shortcut_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = TaskTitleShortcutParser();

  test(
    'parses relative dates and priority shortcuts without changing title',
    () {
      final parsed = parser.parse(
        'Prepare release Tomorrow p1',
        now: DateTime(2026, 12, 15, 12),
      );

      expect(parsed.title, 'Prepare release');
      expect(parsed.dueDate, DateTime(2026, 12, 16));
      expect(parsed.priority, TaskPriority.high);
    },
  );

  test('maps every priority shortcut', () {
    for (final (shortcut, priority) in [
      ('p1', TaskPriority.high),
      ('p2', TaskPriority.medium),
      ('p3', TaskPriority.low),
    ]) {
      final parsed = parser.parse(
        'Finish report $shortcut',
        now: DateTime(2026, 12, 15),
      );

      expect(parsed.priority, priority);
      expect(parsed.title, 'Finish report');
    }
  });

  test(
    'keeps named dates in the future, rolling past dates into next year',
    () {
      final futureDate = parser.parse(
        'Submit report 20 December',
        now: DateTime(2026, 12, 15),
      );
      final nextYear = parser.parse(
        'Plan trip 10 August',
        now: DateTime(2026, 12, 15),
      );
      final sameDay = parser.parse(
        'Deadline 15 December',
        now: DateTime(2026, 12, 15, 19),
      );
      final leapDay = parser.parse(
        'Leap day 29 February',
        now: DateTime(2026, 12, 15),
      );

      expect(futureDate.dueDate, DateTime(2026, 12, 20));
      expect(nextYear.dueDate, DateTime(2027, 8, 10));
      expect(sameDay.dueDate, DateTime(2026, 12, 15));
      expect(leapDay.dueDate, DateTime(2028, 2, 29));
    },
  );

  test('assigns a project and reuses an existing project spelling', () {
    final parsed = parser.parse(
      'Build launch #product_launch',
      now: DateTime(2026, 12, 15),
      existingProjects: ['Product Launch'],
    );

    expect(parsed.title, 'Build launch');
    expect(parsed.projectName, 'Product Launch');
  });

  test('leaves invalid dates and shortcuts inside words as title text', () {
    final parsed = parser.parse(
      'p1review 31 February planning',
      now: DateTime(2026, 12, 15),
    );

    expect(parsed.title, 'p1review 31 February planning');
    expect(parsed.priority, isNull);
    expect(parsed.dueDate, isNull);
  });
}
