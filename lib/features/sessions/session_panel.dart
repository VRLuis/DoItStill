import 'package:flutter/material.dart';

import 'session_repository.dart';

class SessionPanel extends StatelessWidget {
  const SessionPanel({
    required this.selectedTaskId,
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
    this.pomodoroOnly = false,
    super.key,
  });

  final int? selectedTaskId;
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
  final bool pomodoroOnly;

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
        : colorScheme.secondaryContainer;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: timerColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: colorScheme.surface.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.bolt_rounded,
                  color: colorScheme.secondary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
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
                  avatar: Icon(
                    activeSession.status == SessionStatus.running
                        ? Icons.circle
                        : Icons.pause_circle_filled_rounded,
                    size: 12,
                    color: colorScheme.secondary,
                  ),
                  label: Text(_sessionStatusLabel(activeSession.status)),
                ),
            ],
          ),
          if (activeSession != null) ...[
            const SizedBox(height: 12),
            Text(
              'Session for ${activeSession.taskId == null ? 'No task' : activeSession.taskTitle} · '
              '${_sessionModeLabel(activeSession.mode)}',
            ),
            const SizedBox(height: 4),
            Text(
              remainingSeconds == null
                  ? _formatClock(elapsedSeconds)
                  : _formatClock(remainingSeconds),
              key: const Key('session-clock'),
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                color: colorScheme.onSecondaryContainer,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
                height: 1.1,
              ),
            ),
            if (activeSession.targetSeconds != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (elapsedSeconds / activeSession.targetSeconds!)
                      .clamp(0, 1)
                      .toDouble(),
                  minHeight: 6,
                  backgroundColor: colorScheme.surface.withValues(alpha: 0.75),
                  color: colorScheme.secondary,
                ),
              ),
            ],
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
                    activeSession.taskId != selectedTaskId)
                  FilledButton.tonal(
                    onPressed: onStart,
                    child: Text(
                      selectedTaskId == null
                          ? 'Start without a task'
                          : 'Start for this task',
                    ),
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
                  items: [
                    for (final mode
                        in pomodoroOnly
                            ? const [
                                SessionMode.pomodoroWork,
                                SessionMode.shortBreak,
                                SessionMode.longBreak,
                              ]
                            : SessionMode.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(_sessionModeLabel(mode)),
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

  String _sessionStatusLabel(SessionStatus status) => switch (status) {
    SessionStatus.running => 'In progress',
    SessionStatus.paused => 'Paused',
    SessionStatus.completed => 'Completed',
  };
}
