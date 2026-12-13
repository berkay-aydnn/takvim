import 'package:material_ui/material_ui.dart';

import '../models/occurrence.dart';
import '../models/task.dart';
import '../services/api_exceptions.dart';
import '../state/calendar_controller.dart';
import '../utils/colors.dart';
import '../utils/dates.dart';
import '../utils/recurrence_text.dart';

sealed class OccurrenceAction {
  const OccurrenceAction();
}

class ChangedAction extends OccurrenceAction {
  const ChangedAction();
}

class EditTaskAction extends OccurrenceAction {
  const EditTaskAction(this.task);

  final Task task;
}

class EditOccurrenceAction extends OccurrenceAction {
  const EditOccurrenceAction(this.occurrence);

  final Occurrence occurrence;
}

class CopyTaskAction extends OccurrenceAction {
  const CopyTaskAction(this.task, this.occurrence);

  final Task task;
  final Occurrence occurrence;
}

enum _Scope { onlyThisDay, wholeSeries }

class OccurrenceSheet extends StatefulWidget {
  const OccurrenceSheet({super.key, required this.controller, required this.occurrence});

  final CalendarController controller;
  final Occurrence occurrence;

  @override
  State<OccurrenceSheet> createState() => _OccurrenceSheetState();
}

class _OccurrenceSheetState extends State<OccurrenceSheet> {
  Task? _task;
  bool _busy = false;
  String? _error;

  Occurrence get o => widget.occurrence;

  @override
  void initState() {
    super.initState();
    _loadTask();
  }

  Future<void> _loadTask() async {
    try {
      final task = await widget.controller.api.fetchTask(o.taskId);
      if (mounted) setState(() => _task = task);
    } on ApiException catch (e) {
      if (!mounted) return;
      final message = e is NotFoundException ? 'Görev bulunamadı. Silinmiş olabilir.' : e.message;
      setState(() => _error = message);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.of(context).pop(const ChangedAction());
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleDone() {
    final status = o.isDone ? TaskStatus.todo : TaskStatus.done;
    final api = widget.controller.api;
    _run(() async {
      if (!o.isRecurring) {
        await api.updateTask(o.taskId, {'status': status.value});
        return;
      }
      await api.modifyOccurrence(o.taskId, o.occurrenceDate, {
        if (o.isModified) ...{
          'title': o.title,
          'startAt': o.startAt.toUtc().toIso8601String(),
          'endAt': o.endAt.toUtc().toIso8601String(),
        },
        'status': status.value,
      });
    });
  }

  Future<_Scope?> _askScope(String question, {required bool destructive}) {
    return showDialog<_Scope>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(question),
        content: const Text('Bu görev tekrarlıyor.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () => Navigator.pop(context, _Scope.onlyThisDay),
            child: const Text('Sadece bu gün'),
          ),
          TextButton(
            style: destructive
                ? TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error)
                : null,
            onPressed: () => Navigator.pop(context, _Scope.wholeSeries),
            child: const Text('Tüm seri'),
          ),
        ],
      ),
    );
  }

  Future<void> _edit() async {
    final task = _task;
    if (task == null) return;
    if (!o.isRecurring) {
      Navigator.of(context).pop(EditTaskAction(task));
      return;
    }
    final scope = await _askScope('Neyi düzenlemek istiyorsun?', destructive: false);
    if (!mounted || scope == null) return;
    Navigator.of(context)
        .pop(scope == _Scope.onlyThisDay ? EditOccurrenceAction(o) : EditTaskAction(task));
  }

  Future<void> _delete() async {
    final api = widget.controller.api;
    if (o.isRecurring) {
      final scope = await _askScope('Neyi silmek istiyorsun?', destructive: true);
      if (!mounted || scope == null) return;
      await _run(
        () => scope == _Scope.onlyThisDay
            ? api.cancelOccurrence(o.taskId, o.occurrenceDate)
            : api.deleteTask(o.taskId),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bu görev silinsin mi?'),
        content: const Text('Geri alınamaz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Evet, sil'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _run(() => api.deleteTask(o.taskId));
  }

  @override
  Widget build(BuildContext context) {
    final color = parseHexColor(widget.controller.colorHexOf(o));
    final calendar = widget.controller.calendarOf(o.calendarId);
    final task = _task;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 6, backgroundColor: color),
                const SizedBox(width: 8),
                Text(
                  [calendar?.name ?? '', if (o.isRecurring) 'tekrarlayan'].join(' · '),
                  style: textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              o.title,
              style: textTheme.headlineSmall?.copyWith(
                decoration: o.isDone ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.schedule,
              text:
                  '${formatDayTitle(o.startAt)}\n'
                  '${formatTime(o.startAt)}–${formatTime(o.endAt)} · ${formatDuration(o.duration)}',
            ),
            if (task?.recurrence != null)
              _InfoRow(
                icon: Icons.repeat,
                text:
                    describeRecurrence(task!.recurrence!, task.startAt.toLocal()) +
                    (o.isModified ? ' (bu gün değiştirildi)' : ''),
              ),
            if (o.location != null) _InfoRow(icon: Icons.place_outlined, text: o.location!),
            if (o.instructor != null) _InfoRow(icon: Icons.person_outline, text: o.instructor!),
            if (o.reminderMinutesBefore != null)
              _InfoRow(
                icon: Icons.notifications_none,
                text: reminderLabel(o.reminderMinutesBefore!),
              ),
            if (o.description != null) _InfoRow(icon: Icons.notes, text: o.description!),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: o.isDone
                  ? OutlinedButton(
                      onPressed: _busy ? null : _toggleDone,
                      child: const Text('Geri al'),
                    )
                  : FilledButton.icon(
                      onPressed: _busy ? null : _toggleDone,
                      icon: const Icon(Icons.check),
                      label: const Text('Tamamlandı'),
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy || task == null ? null : _edit,
                    child: const Text('Düzenle'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy || task == null
                        ? null
                        : () => Navigator.of(context).pop(CopyTaskAction(task, o)),
                    child: const Text('Kopyala'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: _busy ? null : _delete,
                    child: const Text('Sil'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
