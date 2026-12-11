import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../models/occurrence.dart';
import '../services/api_exceptions.dart';
import '../state/calendar_controller.dart';
import '../utils/colors.dart';
import '../utils/dates.dart';

const _headerHeight = 60.0;
const _rowHeight = 52.0;
const _footerHeight = 44.0;
const _narrowBreakpoint = 600.0;
const _narrowDayWidth = 52.0;
const _narrowSummaryWidth = 64.0;
const _wideSummaryWidth = 72.0;

class TallyView extends StatefulWidget {
  const TallyView({
    super.key,
    required this.controller,
    required this.weekStart,
    required this.onTapOccurrence,
  });

  final CalendarController controller;
  final DateTime weekStart;
  final ValueChanged<Occurrence> onTapOccurrence;

  @override
  State<TallyView> createState() => _TallyViewState();
}

class _TallyViewState extends State<TallyView> {
  final _leftVertical = ScrollController();
  final _rightVertical = ScrollController();
  final _horizontal = ScrollController();
  final _busyKeys = <String>{};
  bool _syncingVertical = false;

  @override
  void initState() {
    super.initState();
    _leftVertical.addListener(_onLeftScroll);
    _rightVertical.addListener(_onRightScroll);
  }

  @override
  void dispose() {
    _leftVertical.removeListener(_onLeftScroll);
    _rightVertical.removeListener(_onRightScroll);
    _leftVertical.dispose();
    _rightVertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  void _onLeftScroll() => _syncVertical(_leftVertical, _rightVertical);

  void _onRightScroll() => _syncVertical(_rightVertical, _leftVertical);

  void _syncVertical(ScrollController source, ScrollController target) {
    if (_syncingVertical || !source.hasClients || !target.hasClients) return;
    final targetOffset = source.offset.clamp(
      target.position.minScrollExtent,
      target.position.maxScrollExtent,
    );
    if ((target.offset - targetOffset).abs() < 0.5) return;
    _syncingVertical = true;
    target.jumpTo(targetOffset);
    _syncingVertical = false;
  }

  List<_TallyRow> _buildRows(List<DateTime> days) {
    final byTask = <String, List<Occurrence?>>{};
    final firstOfTask = <String, Occurrence>{};

    for (var i = 0; i < days.length; i++) {
      final items = widget.controller.occurrencesOn(days[i])
        ..sort((a, b) => a.startAt.compareTo(b.startAt));
      for (final o in items) {
        if (i > 0 && o.startAt.isBefore(days[i])) continue;
        final slots = byTask.putIfAbsent(o.taskId, () => List<Occurrence?>.filled(7, null));
        slots[i] ??= o;
        final currentFirst = firstOfTask[o.taskId];
        if (currentFirst == null || o.startAt.isBefore(currentFirst.startAt)) {
          firstOfTask[o.taskId] = o;
        }
      }
    }

    final rows = <_TallyRow>[
      for (final entry in byTask.entries)
        _TallyRow(
          taskId: entry.key,
          first: firstOfTask[entry.key]!,
          color: parseHexColor(widget.controller.colorHexOf(firstOfTask[entry.key]!)),
          byDay: entry.value,
        ),
    ];

    rows.sort((a, b) {
      final aMin = a.first.startAt.hour * 60 + a.first.startAt.minute;
      final bMin = b.first.startAt.hour * 60 + b.first.startAt.minute;
      if (aMin != bMin) return aMin.compareTo(bMin);
      final byStart = a.first.startAt.compareTo(b.first.startAt);
      if (byStart != 0) return byStart;
      return a.taskId.compareTo(b.taskId);
    });

    return rows;
  }

  Future<void> _toggle(Occurrence o) async {
    final key = o.key;
    if (_busyKeys.contains(key)) return;
    setState(() => _busyKeys.add(key));
    try {
      await widget.controller.setDone(o, !o.isDone);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busyKeys.remove(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final scheme = Theme.of(context).colorScheme;
        final monday = startOfDay(widget.weekStart);
        final days = [for (var i = 0; i < 7; i++) addDays(monday, i)];
        final today = widget.controller.now;
        final rows = _buildRows(days);

        if (rows.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.event_available_outlined, size: 40, color: scheme.onSurfaceVariant),
                const SizedBox(height: 12),
                Text(
                  'Bu hafta görev yok',
                  style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        }

        final dailyDone = [
          for (var i = 0; i < 7; i++) rows.where((row) => row.byDay[i]?.isDone == true).length,
        ];
        final totalDone = rows.fold<int>(0, (sum, row) => sum + row.doneCount);
        final totalOccurrences = rows.fold<int>(0, (sum, row) => sum + row.totalCount);

        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
              PointerDeviceKind.stylus,
            },
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth;
              final isNarrow = maxWidth < _narrowBreakpoint;
              final taskWidth = isNarrow
                  ? (maxWidth * 0.36).clamp(124.0, 164.0)
                  : (maxWidth * 0.28).clamp(168.0, 260.0);
              final summaryWidth = isNarrow ? _narrowSummaryWidth : _wideSummaryWidth;
              final dayWidth = isNarrow
                  ? ((maxWidth - taskWidth - summaryWidth) / 7).clamp(
                      _narrowDayWidth,
                      double.infinity,
                    )
                  : ((maxWidth - taskWidth - summaryWidth) / 7).clamp(48.0, double.infinity);
              final rightWidth = dayWidth * 7 + summaryWidth;
              final contentHeight = rows.length * _rowHeight;
              final bodyHeight = constraints.hasBoundedHeight
                  ? contentHeight.clamp(
                      0.0,
                      (constraints.maxHeight - _headerHeight - _footerHeight).clamp(
                        0.0,
                        double.infinity,
                      ),
                    )
                  : contentHeight;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: taskWidth,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _TaskColumnHeader(height: _headerHeight),
                        SizedBox(
                          height: bodyHeight,
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                            child: SingleChildScrollView(
                              controller: _leftVertical,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final row in rows)
                                    _TaskRowHeader(
                                      row: row,
                                      height: _rowHeight,
                                      onTap: () => widget.onTapOccurrence(row.first),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _FooterLabelCell(height: _footerHeight),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _horizontal,
                      scrollDirection: Axis.horizontal,
                      physics: isNarrow ? null : const NeverScrollableScrollPhysics(),
                      child: SizedBox(
                        width: rightWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: _headerHeight,
                              child: Row(
                                children: [
                                  for (final day in days)
                                    SizedBox(
                                      width: dayWidth,
                                      child: _DayHeaderCell(day: day, today: today),
                                    ),
                                  SizedBox(width: summaryWidth, child: const _SummaryHeaderCell()),
                                ],
                              ),
                            ),
                            SizedBox(
                              height: bodyHeight,
                              child: SingleChildScrollView(
                                controller: _rightVertical,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (final row in rows)
                                      SizedBox(
                                        height: _rowHeight,
                                        child: Row(
                                          children: [
                                            for (var i = 0; i < 7; i++)
                                              SizedBox(
                                                width: dayWidth,
                                                child: _TallyCell(
                                                  day: days[i],
                                                  isToday: isSameDay(days[i], today),
                                                  occurrence: row.byDay[i],
                                                  color: row.color,
                                                  busy:
                                                      row.byDay[i] != null &&
                                                      _busyKeys.contains(row.byDay[i]!.key),
                                                  onTap: row.byDay[i] == null
                                                      ? null
                                                      : () => _toggle(row.byDay[i]!),
                                                ),
                                              ),
                                            SizedBox(
                                              width: summaryWidth,
                                              child: _WeeklyCountCell(
                                                done: row.doneCount,
                                                total: row.totalCount,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(
                              height: _footerHeight,
                              child: Row(
                                children: [
                                  for (var i = 0; i < 7; i++)
                                    SizedBox(
                                      width: dayWidth,
                                      child: _DailyTotalCell(
                                        count: dailyDone[i],
                                        isToday: isSameDay(days[i], today),
                                      ),
                                    ),
                                  SizedBox(
                                    width: summaryWidth,
                                    child: _FooterSummaryCell(
                                      done: totalDone,
                                      total: totalOccurrences,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _TallyRow {
  const _TallyRow({
    required this.taskId,
    required this.first,
    required this.color,
    required this.byDay,
  });

  final String taskId;
  final Occurrence first;
  final Color color;
  final List<Occurrence?> byDay;

  String get title => first.title;

  int get totalCount => byDay.whereType<Occurrence>().length;

  int get doneCount => byDay.whereType<Occurrence>().where((o) => o.isDone).length;
}

class _TaskColumnHeader extends StatelessWidget {
  const _TaskColumnHeader({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: height,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Text(
        'Görev',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _DayHeaderCell extends StatelessWidget {
  const _DayHeaderCell({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = isSameDay(day, today);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isToday ? scheme.primary.withValues(alpha: 0.05) : null,
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            formatWeekdayShort(day),
            style: TextStyle(
              fontSize: 12,
              color: isToday ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: isToday
                ? BoxDecoration(color: scheme.primary, shape: BoxShape.circle)
                : null,
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: isToday ? scheme.onPrimary : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryHeaderCell extends StatelessWidget {
  const _SummaryHeaderCell();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Text(
        'Hafta',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _TaskRowHeader extends StatelessWidget {
  const _TaskRowHeader({required this.row, required this.height, required this.onTap});

  final _TallyRow row;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: height,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: row.color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      formatTime(row.first.startAt),
                      maxLines: 1,
                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TallyCell extends StatelessWidget {
  const _TallyCell({
    required this.day,
    required this.isToday,
    required this.occurrence,
    required this.color,
    required this.busy,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final Occurrence? occurrence;
  final Color color;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final o = occurrence;
    final decoration = BoxDecoration(
      color: isToday ? scheme.primary.withValues(alpha: 0.05) : null,
      border: Border(
        left: BorderSide(color: scheme.outlineVariant),
        bottom: BorderSide(color: scheme.outlineVariant),
      ),
    );

    if (o == null) {
      return DecoratedBox(
        decoration: decoration,
        child: Center(
          child: Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.25),
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }

    final box = busy
        ? Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: color, width: 1.5),
            ),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            ),
          )
        : Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: o.isDone ? color : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: color, width: 2),
            ),
            child: o.isDone ? Icon(Icons.check, size: 17, color: readableOn(color)) : null,
          );

    return DecoratedBox(
      decoration: decoration,
      child: Semantics(
        button: true,
        checked: o.isDone,
        label: '${o.title} ${formatWeekdayShort(day)} ${day.day}',
        child: Tooltip(
          message: '${o.title} · ${formatTime(o.startAt)}',
          waitDuration: const Duration(milliseconds: 400),
          child: InkWell(
            key: ValueKey('tally-cell-${o.key}'),
            onTap: busy ? null : onTap,
            child: Center(child: box),
          ),
        ),
      ),
    );
  }
}

class _WeeklyCountCell extends StatelessWidget {
  const _WeeklyCountCell({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allDone = total > 0 && done == total;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Text(
        '$done/$total',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: allDone ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _FooterLabelCell extends StatelessWidget {
  const _FooterLabelCell({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: height,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.check, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Toplam',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyTotalCell extends StatelessWidget {
  const _DailyTotalCell({required this.count, required this.isToday});

  final int count;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isToday ? scheme.primary.withValues(alpha: 0.08) : scheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          top: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: count > 0
              ? (isToday ? scheme.primary : scheme.onSurface)
              : scheme.onSurfaceVariant.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

class _FooterSummaryCell extends StatelessWidget {
  const _FooterSummaryCell({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allDone = total > 0 && done == total;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          top: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Text(
        '$done/$total',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: allDone ? scheme.primary : scheme.onSurface,
        ),
      ),
    );
  }
}
