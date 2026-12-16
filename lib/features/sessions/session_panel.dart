import 'package:flutter/material.dart';

import '../tasks/task_repository.dart';
import 'session_repository.dart';

class SessionPanel extends StatelessWidget {
  const SessionPanel({
    required this.selectedTask,
    required this.activeSession,
    required this.recommendedNextMode,
    required this.selectedSessionMode,
    required this.countdownSecondsController,
    required this.workDurationMinutesController,
    required this.shortBreakMinutesController,
    required this.longBreakMinutesController,
    required this.longBreakIntervalController,
    required this.onSessionModeChanged,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onFinish,
    required this.onDiscard,
    required this.onSavePomodoroSettings,
    super.key,
  });

  final TaskRecord selectedTask;
  final SessionRecord? activeSession;
  final SessionMode? recommendedNextMode;
  final SessionMode selectedSessionMode;
  final TextEditingController countdownSecondsController;
  final TextEditingController workDurationMinutesController;
  final TextEditingController shortBreakMinutesController;
  final TextEditingController longBreakMinutesController;
  final TextEditingController longBreakIntervalController;
  final ValueChanged<SessionMode> onSessionModeChanged;
  final VoidCallback onStart;
  final ValueChanged<int> onPause;
  final ValueChanged<int> onResume;
  final ValueChanged<int> onFinish;
  final ValueChanged<SessionRecord> onDiscard;
  final VoidCallback onSavePomodoroSettings;

  @override
  Widget build(BuildContext context) {
    final activeSession = this.activeSession;
    final elapsedSeconds = activeSession?.elapsedAt(DateTime.now()) ?? 0;
    final remainingSeconds = activeSession?.targetSeconds == null
        ? null
        : (activeSession!.targetSeconds! - elapsedSeconds).clamp(0, 1 << 31);
    final colorScheme = Theme.of(context).colorScheme;
    final timerColor = activeSession == null
        ? colorScheme.surfaceContainerLow
        : colorScheme.primaryContainer;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: timerColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Focus session',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (activeSession != null)
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(activeSession.status.name),
                ),
            ],
          ),
          if (activeSession != null) ...[
            const SizedBox(height: 12),
            Text(
              'Session for ${activeSession.taskTitle} · '
              '${_sessionModeLabel(activeSession.mode)}',
            ),
            const SizedBox(height: 4),
            Text(
              remainingSeconds == null
                  ? _formatClock(elapsedSeconds)
                  : _formatClock(remainingSeconds),
              key: const Key('session-clock'),
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (activeSession.status == SessionStatus.running)
                  OutlinedButton.icon(
                    onPressed: () => onPause(activeSession.id),
                    icon: const Icon(Icons.pause_rounded),
                    label: const Text('Pause'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () => onResume(activeSession.id),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Resume'),
                  ),
                if (activeSession.status == SessionStatus.paused &&
                    activeSession.taskId != selectedTask.id)
                  FilledButton.tonal(
                    onPressed: onStart,
                    child: const Text('Start for this task'),
                  ),
                FilledButton.tonal(
                  onPressed: () => onFinish(activeSession.id),
                  child: const Text('Finish and record'),
                ),
                TextButton(
                  onPressed: () => onDiscard(activeSession),
                  child: const Text('Discard'),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 6),
            Text(
              recommendedNextMode == null
                  ? 'Choose a mode and give this task your full attention.'
                  : 'Recommended next: '
                        '${_sessionModeLabel(recommendedNextMode!)}. '
                        'Start when you are ready.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<SessionMode>(
                  key: const Key('session-mode-dropdown'),
                  value: selectedSessionMode,
                  items: const [
                    DropdownMenuItem(
                      value: SessionMode.pomodoroWork,
                      child: Text('Pomodoro work'),
                    ),
                    DropdownMenuItem(
                      value: SessionMode.shortBreak,
                      child: Text('Short break'),
                    ),
                    DropdownMenuItem(
                      value: SessionMode.longBreak,
                      child: Text('Long break'),
                    ),
                    DropdownMenuItem(
                      value: SessionMode.stopwatch,
                      child: Text('Stopwatch'),
                    ),
                    DropdownMenuItem(
                      value: SessionMode.countdown,
                      child: Text('Countdown'),
                    ),
                  ],
                  onChanged: (mode) {
                    if (mode != null) {
                      onSessionModeChanged(mode);
                    }
                  },
                ),
                if (selectedSessionMode == SessionMode.countdown)
                  SizedBox(
                    width: 160,
                    child: TextField(
                      controller: countdownSecondsController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Duration (seconds)',
                      ),
                    ),
                  ),
                FilledButton.icon(
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start session'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Material(
              color: colorScheme.surfaceContainerLow,
              child: _buildPomodoroSettings(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPomodoroSettings() => ExpansionTile(
    key: const Key('pomodoro-settings-expansion'),
    title: const Text('Pomodoro settings'),
    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    children: [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          _pomodoroSettingField(
            key: const Key('pomodoro-work-minutes'),
            label: 'Work (minutes)',
            controller: workDurationMinutesController,
          ),
          _pomodoroSettingField(
            key: const Key('pomodoro-short-break-minutes'),
            label: 'Short break (minutes)',
            controller: shortBreakMinutesController,
          ),
          _pomodoroSettingField(
            key: const Key('pomodoro-long-break-minutes'),
            label: 'Long break (minutes)',
            controller: longBreakMinutesController,
          ),
          _pomodoroSettingField(
            key: const Key('pomodoro-long-break-interval'),
            label: 'Long break after',
            controller: longBreakIntervalController,
          ),
        ],
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.tonal(
          key: const Key('save-pomodoro-settings'),
          onPressed: onSavePomodoroSettings,
          child: const Text('Save Pomodoro settings'),
        ),
      ),
    ],
  );

  Widget _pomodoroSettingField({
    required Key key,
    required String label,
    required TextEditingController controller,
  }) => SizedBox(
    width: 150,
    child: TextField(
      key: key,
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label),
    ),
  );

  String _formatClock(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${remainingSeconds.toString().padLeft(2, '0')}';
  }

  String _sessionModeLabel(SessionMode mode) => switch (mode) {
    SessionMode.pomodoroWork => 'Pomodoro work',
    SessionMode.shortBreak => 'Short break',
    SessionMode.longBreak => 'Long break',
    SessionMode.stopwatch => 'Stopwatch',
    SessionMode.countdown => 'Countdown',
  };
}
