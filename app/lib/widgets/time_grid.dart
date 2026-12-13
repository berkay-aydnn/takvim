import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/calendar_layer.dart';
import '../models/occurrence.dart';
import '../state/calendar_controller.dart';
import '../utils/colors.dart';
import '../utils/dates.dart';

const hourHeight = 48.0;
const minHourHeight = 24.0;
const maxHourHeight = 120.0;
const _zoomStep = 12.0;
const _timeColumnWidth = 56.0;
const _headerHeight = 60.0;

class TimeGrid extends StatefulWidget {
  const TimeGrid({
    super.key,
    required this.controller,
    required this.onTapOccurrence,
    required this.onTapSlot,
    required this.onFirstDayChanged,
    this.onMoveOccurrence,
    this.onZoomChanged,
    this.stampTemplate,
    this.active = true,
  });

  final CalendarController controller;
  final ValueChanged<Occurrence> onTapOccurrence;
  final ValueChanged<DateTime> onTapSlot;
  final ValueChanged<DateTime> onFirstDayChanged;
  final Future<void> Function(Occurrence occurrence, DateTime newStart)? onMoveOccurrence;
  final ValueChanged<double>? onZoomChanged;
  final TaskTemplate? stampTemplate;
  final bool active;

  @override
  State<TimeGrid> createState() => TimeGridState();
}

class TimeGridState extends State<TimeGrid> {
  late final DateTime _anchor = startOfDay(widget.controller.now);
  final _vertical = ScrollController(initialScrollOffset: 7.5 * hourHeight);
  final _bodyViewportKey = GlobalKey();
  ScrollController? _body;
  ScrollController? _header;
  double _hourHeight = hourHeight;
  double _columnWidth = 0;
  int _visibleDays = 7;
  int? _firstIndex;
  Timer? _clock;
  Timer? _autoScrollTimer;
  Offset? _lastDragGlobalPos;
  _Placed? _dragging;
  DateTime? _dragSourceDay;
  DateTime? _dragPreviewDay;
  int? _dragPreviewMinutes;
  double _lastFeedbackLocalDy = 0;
  final _activePointers = <int, Offset>{};
  double? _pinchStartDistance;
  double? _pinchStartHourHeight;
  double? _pinchAnchorHours;
  double? _pendingScrollOffset;

  DateTime get firstVisibleDay => _dayAt(_firstIndex ?? 0);
  double get currentHourHeight => _hourHeight;
  double get zoomLevel => _hourHeight / hourHeight;
  bool get _isPinching => _pinchStartDistance != null;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && widget.active) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant TimeGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (widget.active && !oldWidget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _autoScrollTimer?.cancel();
    _clock?.cancel();
    _vertical.dispose();
    _body?.dispose();
    _header?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted && widget.active) setState(() {});
  }

  DateTime _dayAt(int index) => addDays(_anchor, index);

  int _indexOf(DateTime day) {
    final a = DateTime.utc(_anchor.year, _anchor.month, _anchor.day);
    final b = DateTime.utc(day.year, day.month, day.day);
    return b.difference(a).inDays;
  }

  int _homeIndex() {
    final today = widget.controller.now;
    return _indexOf(_visibleDays == 7 ? startOfWeek(today) : today);
  }

  void _configure(double width, int visibleDays) {
    if (width == _columnWidth && visibleDays == _visibleDays && _body != null) return;
    _columnWidth = width;
    _visibleDays = visibleDays;
    _firstIndex ??= _homeIndex();
    final offset = _firstIndex! * width;
    if (_body == null) {
      _body = ScrollController(initialScrollOffset: offset)..addListener(_onBodyScroll);
      _header = ScrollController(initialScrollOffset: offset);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_body!.hasClients) _body!.jumpTo(_firstIndex! * _columnWidth);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
  }

  void _onBodyScroll() {
    final body = _body!;
    if (_header!.hasClients) _header!.jumpTo(body.offset);
    final index = (body.offset / _columnWidth).round();
    if (index != _firstIndex) {
      _firstIndex = index;
      _report();
    }
  }

  void _report() {
    if (!mounted || !widget.active) return;
    final first = firstVisibleDay;
    widget.onFirstDayChanged(first);
    widget.controller.showRange(first, addDays(first, _visibleDays));
  }

  void _animateToIndex(int index) {
    final body = _body;
    if (body == null || !body.hasClients) return;
    body.animateTo(
      index * _columnWidth,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  void stepPage(int direction) => _animateToIndex((_firstIndex ?? 0) + direction * _visibleDays);

  void goToToday() => _animateToIndex(_homeIndex());

  void zoomIn() => setHourHeight(_hourHeight + _zoomStep);

  void zoomOut() => setHourHeight(_hourHeight - _zoomStep);

  void resetZoom() => setHourHeight(hourHeight);

  void setHourHeight(double target, {double? focalLocalY, double? anchorHours}) {
    final next = target.clamp(minHourHeight, maxHourHeight);
    if ((next - _hourHeight).abs() < 0.05) return;

    final box = _bodyViewportKey.currentContext?.findRenderObject() as RenderBox?;
    final viewportHeight = (box != null && box.hasSize) ? box.size.height : 0.0;
    final focalY = (focalLocalY ?? viewportHeight / 2).clamp(
      0.0,
      viewportHeight > 0 ? viewportHeight : double.infinity,
    );
    final currentOffset = _vertical.hasClients ? _vertical.offset : 0.0;
    final hours = anchorHours ?? (currentOffset + focalY) / _hourHeight;
    final maxScroll = (24 * next - viewportHeight).clamp(0.0, double.infinity);
    final nextOffset = (hours * next - focalY).clamp(0.0, maxScroll);

    setState(() => _hourHeight = next);
    widget.onZoomChanged?.call(zoomLevel);

    _pendingScrollOffset = nextOffset;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final offset = _pendingScrollOffset;
      _pendingScrollOffset = null;
      if (offset != null && mounted && _vertical.hasClients) {
        _vertical.jumpTo(offset.clamp(0.0, _vertical.position.maxScrollExtent));
      }
    });
  }

  double _viewportLocalY(Offset globalPos) {
    final box = _bodyViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 0;
    return box.globalToLocal(globalPos).dy.clamp(0.0, box.size.height);
  }

  void _onPointerDown(PointerDownEvent event) {
    _activePointers[event.pointer] = event.position;
    if (_activePointers.length == 2 && !_isPinching) {
      if (_dragging != null) _endDrag();
      final points = _activePointers.values.toList(growable: false);
      final distance = (points[0] - points[1]).distance;
      final focal = (points[0] + points[1]) / 2;
      final focalLocalY = _viewportLocalY(focal);
      final currentOffset = _vertical.hasClients ? _vertical.offset : 0.0;
      setState(() {
        _pinchStartDistance = distance < 10 ? 10 : distance;
        _pinchStartHourHeight = _hourHeight;
        _pinchAnchorHours = (currentOffset + focalLocalY) / _hourHeight;
      });
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScaleEvent) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        if (!mounted) return;
        setHourHeight(_hourHeight * event.scale, focalLocalY: _viewportLocalY(event.position));
      });
      return;
    }
    if (event is PointerScrollEvent &&
        (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) &&
        event.scrollDelta.dy != 0) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        if (!mounted) return;
        final factor = event.scrollDelta.dy < 0 ? 1.15 : 1 / 1.15;
        setHourHeight(_hourHeight * factor, focalLocalY: _viewportLocalY(event.position));
      });
    }
  }

  void reveal(DateTime day) {
    final index = _indexOf(day);
    final first = _firstIndex ?? 0;
    if (index >= first && index < first + _visibleDays) return;
    _animateToIndex(_visibleDays == 7 ? _indexOf(startOfWeek(day)) : index);
  }

  void _snapHorizontal() {
    final body = _body;
    if (body == null || !body.hasClients || _columnWidth <= 0) return;
    final target = (body.offset / _columnWidth).round() * _columnWidth;
    if ((target - body.offset).abs() > 0.5) {
      Future.microtask(() {
        if (body.hasClients) {
          body.animateTo(
            target,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  bool _onScrollEnd(ScrollEndNotification notification) {
    if (notification.metrics.axis != Axis.horizontal) return false;
    _snapHorizontal();
    return false;
  }

  int _snapMinutes15(double localDy) {
    final snapped = ((localDy - 1) / _hourHeight * 60 / 15).round() * 15;
    return snapped.clamp(0, 24 * 60 - 15);
  }

  DateTime _computeNewStart(Occurrence occurrence, DateTime targetDay, int visibleMinutes) {
    final sourceDay = _dragSourceDay;
    final slice = _dragging;
    if (slice != null && sourceDay != null && occurrence.startAt.isBefore(slice.start)) {
      final dayShift = _indexOf(targetDay) - _indexOf(sourceDay);
      return DateTime(
        occurrence.startAt.year,
        occurrence.startAt.month,
        occurrence.startAt.day + dayShift,
        occurrence.startAt.hour,
        occurrence.startAt.minute + visibleMinutes,
      );
    }
    return DateTime(targetDay.year, targetDay.month, targetDay.day, 0, visibleMinutes);
  }

  void _startDrag(_Placed placed, DateTime sourceDay) {
    setState(() {
      _dragging = placed;
      _dragSourceDay = sourceDay;
      _dragPreviewDay = null;
      _dragPreviewMinutes = null;
    });
  }

  void _updateDragPreview(DateTime day, double localDy) {
    final minutes = _snapMinutes15(localDy);
    _lastFeedbackLocalDy = localDy;
    if (_dragPreviewDay == null ||
        !isSameDay(_dragPreviewDay!, day) ||
        _dragPreviewMinutes != minutes) {
      setState(() {
        _dragPreviewDay = day;
        _dragPreviewMinutes = minutes;
      });
    }
  }

  void _leaveDragTarget(DateTime day) {
    if (_dragPreviewDay != null && isSameDay(_dragPreviewDay!, day)) {
      setState(() {
        _dragPreviewDay = null;
        _dragPreviewMinutes = null;
      });
    }
  }

  void _acceptDrag(Occurrence occurrence, DateTime targetDay, double localDy) {
    final visibleMinutes = _snapMinutes15(localDy);
    final newStart = _computeNewStart(occurrence, targetDay, visibleMinutes);
    _endDrag();
    if (!newStart.isAtSameMomentAs(occurrence.startAt)) {
      widget.onMoveOccurrence?.call(occurrence, newStart);
    }
  }

  void _endDrag() {
    _stopAutoScroll();
    if (_dragging != null || _dragPreviewDay != null) {
      setState(() {
        _dragging = null;
        _dragSourceDay = null;
        _dragPreviewDay = null;
        _dragPreviewMinutes = null;
      });
    }
    _snapHorizontal();
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _lastDragGlobalPos = null;
  }

  Offset _edgeScrollDelta(Offset globalPos) {
    final box = _bodyViewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Offset.zero;
    final origin = box.localToGlobal(Offset.zero);
    final size = box.size;
    final gridLeft = origin.dx + _timeColumnWidth;
    final gridRight = origin.dx + size.width;
    final edgeX = (gridRight - gridLeft) * 0.08;
    double dx = 0;
    if (globalPos.dx < gridLeft + edgeX) {
      dx = -14;
    } else if (globalPos.dx > gridRight - edgeX) {
      dx = 14;
    }
    final top = origin.dy;
    final bottom = origin.dy + size.height;
    double dy = 0;
    if (globalPos.dy < top + 40) {
      dy = -12;
    } else if (globalPos.dy > bottom - 40) {
      dy = 12;
    }
    return Offset(dx, dy);
  }

  void _onDragUpdate(DragUpdateDetails details) => _trackDrag(details.globalPosition);

  void _onPointerMove(PointerMoveEvent event) {
    if (_activePointers.containsKey(event.pointer)) {
      _activePointers[event.pointer] = event.position;
    }
    if (_isPinching && _activePointers.length >= 2) {
      final points = _activePointers.values.toList(growable: false);
      final distance = (points[0] - points[1]).distance;
      final focal = (points[0] + points[1]) / 2;
      final scale = distance / _pinchStartDistance!;
      setHourHeight(
        _pinchStartHourHeight! * scale,
        focalLocalY: _viewportLocalY(focal),
        anchorHours: _pinchAnchorHours,
      );
      return;
    }
    if (_dragging != null) _trackDrag(event.position);
  }

  void _onPointerEnd(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_isPinching && _activePointers.length < 2) {
      setState(() {
        _pinchStartDistance = null;
        _pinchStartHourHeight = null;
        _pinchAnchorHours = null;
      });
    }
    if (_dragging == null) return;
    scheduleMicrotask(() {
      if (mounted && _dragging != null) _endDrag();
    });
  }

  void _trackDrag(Offset globalPosition) {
    _lastDragGlobalPos = globalPosition;
    final delta = _edgeScrollDelta(globalPosition);
    if (delta == Offset.zero) {
      _autoScrollTimer?.cancel();
      _autoScrollTimer = null;
      return;
    }
    _autoScrollTimer ??= Timer.periodic(const Duration(milliseconds: 40), (_) => _autoScrollTick());
  }

  void _autoScrollTick() {
    final pos = _lastDragGlobalPos;
    if (!mounted || pos == null || _dragging == null) {
      _stopAutoScroll();
      return;
    }
    final delta = _edgeScrollDelta(pos);
    if (delta == Offset.zero) {
      _autoScrollTimer?.cancel();
      _autoScrollTimer = null;
      return;
    }
    if (delta.dy != 0 && _vertical.hasClients) {
      final prev = _vertical.offset;
      final next = (prev + delta.dy).clamp(0.0, _vertical.position.maxScrollExtent);
      if (next != prev) {
        _vertical.jumpTo(next);
        if (_dragPreviewDay != null) {
          _lastFeedbackLocalDy += next - prev;
          final minutes = _snapMinutes15(_lastFeedbackLocalDy);
          if (minutes != _dragPreviewMinutes) {
            setState(() => _dragPreviewMinutes = minutes);
          }
        }
      }
    }
    if (delta.dx != 0 && _body != null && _body!.hasClients) {
      _body!.jumpTo(_body!.offset + delta.dx);
    }
  }

  Widget _infiniteRow({
    required ScrollController? controller,
    ScrollPhysics? physics,
    required Widget Function(int index) builder,
  }) {
    const forward = ValueKey('forward');
    return CustomScrollView(
      controller: controller,
      physics: physics,
      scrollDirection: Axis.horizontal,
      center: forward,
      slivers: [
        SliverFixedExtentList(
          itemExtent: _columnWidth,
          delegate: SliverChildBuilderDelegate((context, i) => builder(-1 - i)),
        ),
        SliverFixedExtentList(
          key: forward,
          itemExtent: _columnWidth,
          delegate: SliverChildBuilderDelegate((context, i) => builder(i)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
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
          final available = constraints.maxWidth - _timeColumnWidth;
          final visibleDays = constraints.maxWidth < 600 ? 3 : (constraints.maxWidth < 900 ? 5 : 7);
          _configure(available / visibleDays, visibleDays);
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerEnd,
            onPointerCancel: _onPointerEnd,
            onPointerSignal: _onPointerSignal,
            child: Column(
              children: [
                SizedBox(
                  height: _headerHeight,
                  child: Row(
                    children: [
                      const SizedBox(width: _timeColumnWidth),
                      Expanded(
                        child: _infiniteRow(
                          controller: _header,
                          physics: const NeverScrollableScrollPhysics(),
                          builder: (index) =>
                              _DayHeader(day: _dayAt(index), today: widget.controller.now),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: _bodyViewportKey,
                    controller: _vertical,
                    physics: _isPinching ? const NeverScrollableScrollPhysics() : null,
                    child: SizedBox(
                      height: 24 * _hourHeight,
                      child: Row(
                        children: [
                          _HourLabels(hourHeight: _hourHeight),
                          Expanded(
                            child: NotificationListener<ScrollEndNotification>(
                              onNotification: _onScrollEnd,
                              child: _infiniteRow(
                                controller: _body,
                                physics: _isPinching ? const NeverScrollableScrollPhysics() : null,
                                builder: (index) {
                                  final day = _dayAt(index);
                                  _DragPreview? preview;
                                  if (_dragPreviewDay != null &&
                                      isSameDay(_dragPreviewDay!, day) &&
                                      _dragging != null &&
                                      _dragPreviewMinutes != null) {
                                    preview = _DragPreview(
                                      occurrence: _dragging!.occurrence,
                                      newStart: _computeNewStart(
                                        _dragging!.occurrence,
                                        day,
                                        _dragPreviewMinutes!,
                                      ),
                                      visibleMinutes: _dragPreviewMinutes!,
                                    );
                                  }
                                  return _DayColumn(
                                    day: day,
                                    width: _columnWidth,
                                    hourHeight: _hourHeight,
                                    controller: widget.controller,
                                    onTapOccurrence: widget.onTapOccurrence,
                                    onTapSlot: widget.onTapSlot,
                                    onMoveOccurrence: widget.onMoveOccurrence,
                                    stampTemplate: widget.stampTemplate,
                                    isDragging: _dragging != null,
                                    dragPreview: preview,
                                    onDragStarted: (placed) => _startDrag(placed, day),
                                    onDragUpdate: _onDragUpdate,
                                    onDragMove: (localDy) => _updateDragPreview(day, localDy),
                                    onDragLeave: () => _leaveDragTarget(day),
                                    onDragAccept: (o, localDy) => _acceptDrag(o, day, localDy),
                                    onDragEnded: _endDrag,
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = isSameDay(day, today);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: scheme.outlineVariant),
          bottom: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            day.day == 1
                ? '${formatWeekdayShort(day)} · ${formatMonthShort(day)}'
                : formatWeekdayShort(day),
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

class _HourLabels extends StatelessWidget {
  const _HourLabels({required this.hourHeight});

  final double hourHeight;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return SizedBox(
      width: _timeColumnWidth,
      child: Column(
        children: [
          for (var hour = 0; hour < 24; hour++)
            SizedBox(
              height: hourHeight,
              child: hour == 0
                  ? null
                  : Align(
                      alignment: Alignment.topRight,
                      child: Transform.translate(
                        offset: const Offset(-8, -7),
                        child: Text('${hour.toString().padLeft(2, '0')}:00', style: style),
                      ),
                    ),
            ),
        ],
      ),
    );
  }
}

class _Placed {
  _Placed(this.occurrence, this.start, this.end);

  final Occurrence occurrence;
  final DateTime start;
  final DateTime end;
  int lane = 0;
  int lanes = 1;
}

List<_Placed> _layoutDay(List<Occurrence> items, DateTime dayStart) {
  final dayEnd = addDays(dayStart, 1);
  final placed = [
    for (final o in items)
      _Placed(
        o,
        o.startAt.isBefore(dayStart) ? dayStart : o.startAt,
        o.endAt.isAfter(dayEnd) ? dayEnd : o.endAt,
      ),
  ]..sort((a, b) => a.start.compareTo(b.start));

  var cluster = <_Placed>[];
  var laneEnds = <DateTime>[];
  DateTime? clusterEnd;

  void closeCluster() {
    for (final p in cluster) {
      p.lanes = laneEnds.length;
    }
    cluster = [];
    laneEnds = [];
  }

  for (final p in placed) {
    if (clusterEnd != null && !p.start.isBefore(clusterEnd)) closeCluster();
    var lane = laneEnds.indexWhere((end) => !end.isAfter(p.start));
    if (lane == -1) {
      lane = laneEnds.length;
      laneEnds.add(p.end);
    } else {
      laneEnds[lane] = p.end;
    }
    p.lane = lane;
    cluster.add(p);
    clusterEnd = clusterEnd == null || p.end.isAfter(clusterEnd) ? p.end : clusterEnd;
  }
  closeCluster();
  return placed;
}

double _minutesToY(DateTime dayStart, DateTime time, double hourHeight) =>
    time.difference(dayStart).inMinutes / 60 * hourHeight;

class _DragPreview {
  const _DragPreview({
    required this.occurrence,
    required this.newStart,
    required this.visibleMinutes,
  });

  final Occurrence occurrence;
  final DateTime newStart;
  final int visibleMinutes;
}

class _DayColumn extends StatefulWidget {
  const _DayColumn({
    required this.day,
    required this.width,
    required this.hourHeight,
    required this.controller,
    required this.onTapOccurrence,
    required this.onTapSlot,
    required this.onMoveOccurrence,
    required this.stampTemplate,
    required this.isDragging,
    required this.dragPreview,
    required this.onDragStarted,
    required this.onDragUpdate,
    required this.onDragMove,
    required this.onDragLeave,
    required this.onDragAccept,
    required this.onDragEnded,
  });

  final DateTime day;
  final double width;
  final double hourHeight;
  final CalendarController controller;
  final ValueChanged<Occurrence> onTapOccurrence;
  final ValueChanged<DateTime> onTapSlot;
  final Future<void> Function(Occurrence occurrence, DateTime newStart)? onMoveOccurrence;
  final TaskTemplate? stampTemplate;
  final bool isDragging;
  final _DragPreview? dragPreview;
  final ValueChanged<_Placed> onDragStarted;
  final ValueChanged<DragUpdateDetails> onDragUpdate;
  final ValueChanged<double> onDragMove;
  final VoidCallback onDragLeave;
  final void Function(Occurrence occurrence, double localDy) onDragAccept;
  final VoidCallback onDragEnded;

  @override
  State<_DayColumn> createState() => _DayColumnState();
}

class _DayColumnState extends State<_DayColumn> {
  int? _hoverMinutes;

  double get _hourHeight => widget.hourHeight;

  @override
  void didUpdateWidget(covariant _DayColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stampTemplate == null && _hoverMinutes != null) {
      _hoverMinutes = null;
    }
  }

  int _slotMinutes(double localDy) {
    final minutes = (localDy / _hourHeight * 60).floor().clamp(0, 24 * 60 - 1);
    return (minutes ~/ 30) * 30;
  }

  double? _localDyFromGlobal(Offset globalOffset) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.globalToLocal(globalOffset).dy;
  }

  Widget _buildDragPreview(_DragPreview preview) {
    final day = widget.day;
    final previewStart = DateTime(day.year, day.month, day.day, 0, preview.visibleMinutes);
    final newEnd = preview.newStart.add(preview.occurrence.duration);
    final dayEnd = addDays(day, 1);
    final visibleEnd = newEnd.isAfter(dayEnd) ? dayEnd : newEnd;
    final top = _minutesToY(day, previewStart, _hourHeight) + 1;
    final height =
        (_minutesToY(day, visibleEnd, _hourHeight) -
                _minutesToY(day, previewStart, _hourHeight) -
                2)
            .clamp(18.0, (24 * _hourHeight - top).clamp(18.0, 24 * _hourHeight));
    final color = parseHexColor(widget.controller.colorHexOf(preview.occurrence));
    return Positioned(
      top: top,
      height: height,
      left: 2,
      width: widget.width - 4,
      child: IgnorePointer(
        child: _PreviewBox(
          title: preview.occurrence.title,
          timeLabel: '${formatTime(preview.newStart)}–${formatTime(newEnd)}',
          color: color,
          height: height,
        ),
      ),
    );
  }

  Widget _buildStampPreview(TaskTemplate template, int hoverMinutes) {
    final day = widget.day;
    final previewStart = DateTime(day.year, day.month, day.day, 0, hoverMinutes);
    final previewEnd = previewStart.add(Duration(minutes: template.durationMinutes));
    final top = _minutesToY(day, previewStart, _hourHeight) + 1;
    final maxH = (24 * _hourHeight - top).clamp(18.0, 24 * _hourHeight);
    final height = (template.durationMinutes / 60 * _hourHeight - 2).clamp(18.0, maxH);
    final hex = template.color ?? widget.controller.calendarOf(template.calendarId)?.color;
    final color = parseHexColor(hex);
    return Positioned(
      top: top,
      height: height,
      left: 2,
      width: widget.width - 4,
      child: IgnorePointer(
        child: _PreviewBox(
          title: template.title,
          timeLabel: '${formatTime(previewStart)}–${formatTime(previewEnd)}',
          color: color,
          height: height,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final day = widget.day;
    final scheme = Theme.of(context).colorScheme;
    final now = widget.controller.now;
    final isToday = isSameDay(day, now);
    final placed = _layoutDay(widget.controller.occurrencesOn(day), day);
    final stampTemplate = widget.stampTemplate;

    return DragTarget<Occurrence>(
      onWillAcceptWithDetails: (details) {
        if (widget.onMoveOccurrence == null) return false;
        final dy = _localDyFromGlobal(details.offset);
        if (dy != null) widget.onDragMove(dy);
        return true;
      },
      onMove: (details) {
        final dy = _localDyFromGlobal(details.offset);
        if (dy != null) widget.onDragMove(dy);
      },
      onLeave: (_) => widget.onDragLeave(),
      onAcceptWithDetails: (details) {
        final dy = _localDyFromGlobal(details.offset);
        if (dy != null) {
          widget.onDragAccept(details.data, dy);
        } else {
          widget.onDragEnded();
        }
      },
      builder: (context, _, _) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final rounded = _slotMinutes(details.localPosition.dy);
          widget.onTapSlot(DateTime(day.year, day.month, day.day, 0, rounded));
        },
        child: CustomPaint(
          painter: _GridPainter(
            hourHeight: _hourHeight,
            line: scheme.outlineVariant,
            background: isToday ? scheme.primary.withValues(alpha: 0.05) : null,
          ),
          child: Stack(
            children: [
              if (stampTemplate != null)
                Positioned.fill(
                  child: MouseRegion(
                    onHover: (event) {
                      final rounded = _slotMinutes(event.localPosition.dy);
                      if (_hoverMinutes != rounded) {
                        setState(() => _hoverMinutes = rounded);
                      }
                    },
                    onExit: (_) {
                      if (_hoverMinutes != null) {
                        setState(() => _hoverMinutes = null);
                      }
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              for (final p in placed)
                Builder(
                  builder: (context) {
                    final tileWidth = (widget.width - 4) / p.lanes - 2;
                    final tileHeight =
                        (_minutesToY(day, p.end, _hourHeight) -
                                _minutesToY(day, p.start, _hourHeight) -
                                2)
                            .clamp(18.0, 24 * _hourHeight);
                    final tile = _EventTile(
                      placed: p,
                      hourHeight: _hourHeight,
                      color: parseHexColor(widget.controller.colorHexOf(p.occurrence)),
                      onTap: () => widget.onTapOccurrence(p.occurrence),
                    );
                    return Positioned(
                      top: _minutesToY(day, p.start, _hourHeight) + 1,
                      height: tileHeight,
                      left: p.lane * (widget.width - 4) / p.lanes + 2,
                      width: tileWidth,
                      child: LongPressDraggable<Occurrence>(
                        data: p.occurrence,
                        delay: const Duration(milliseconds: 200),
                        maxSimultaneousDrags: widget.onMoveOccurrence == null ? 0 : 1,
                        onDragStarted: () => widget.onDragStarted(p),
                        onDragUpdate: widget.onDragUpdate,
                        onDragEnd: (_) => widget.onDragEnded(),
                        feedback: SizedBox(
                          width: tileWidth,
                          height: tileHeight,
                          child: Opacity(opacity: 0.75, child: IgnorePointer(child: tile)),
                        ),
                        childWhenDragging: Opacity(opacity: 0.3, child: tile),
                        child: tile,
                      ),
                    );
                  },
                ),
              if (stampTemplate != null && _hoverMinutes != null && !widget.isDragging)
                _buildStampPreview(stampTemplate, _hoverMinutes!),
              if (widget.dragPreview != null) _buildDragPreview(widget.dragPreview!),
              if (isToday)
                Positioned(
                  top: _minutesToY(day, now, _hourHeight) - 4,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(color: scheme.error, shape: BoxShape.circle),
                        ),
                        Expanded(child: Container(height: 2, color: scheme.error)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewBox extends StatelessWidget {
  const _PreviewBox({
    required this.title,
    required this.timeLabel,
    required this.color,
    required this.height,
  });

  final String title;
  final String timeLabel;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final textColor = Theme.of(context).colorScheme.onSurface;
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color, width: 1.5),
      ),
      padding: const EdgeInsets.fromLTRB(5, 2, 4, 2),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxHeight: double.infinity,
          child: height >= 34
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textColor),
                    ),
                    Text(
                      timeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: TextStyle(fontSize: 11, color: textColor.withValues(alpha: 0.85)),
                    ),
                  ],
                )
              : Text(
                  '$timeLabel · $title',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
                ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({required this.hourHeight, required this.line, this.background});

  final double hourHeight;
  final Color line;
  final Color? background;

  @override
  void paint(Canvas canvas, Size size) {
    if (background != null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = background!);
    }
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(Offset.zero, Offset(0, size.height), paint);
    final halfPaint = hourHeight >= 72
        ? (Paint()
            ..color = line.withValues(alpha: 0.35)
            ..strokeWidth = 0.75)
        : null;
    for (var hour = 0; hour < 24; hour++) {
      if (hour > 0) {
        final y = hour * hourHeight;
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      }
      if (halfPaint != null) {
        final halfY = (hour + 0.5) * hourHeight;
        canvas.drawLine(Offset(0, halfY), Offset(size.width, halfY), halfPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.hourHeight != hourHeight || old.line != line || old.background != background;
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.placed,
    required this.hourHeight,
    required this.color,
    required this.onTap,
  });

  final _Placed placed;
  final double hourHeight;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = placed.occurrence;
    final foreground = readableOn(color);
    final height = _minutesToY(placed.start, placed.end, hourHeight);
    final time = '${formatTime(o.startAt)}–${formatTime(o.endAt)}';
    final decoration = o.isDone ? TextDecoration.lineThrough : null;

    return Opacity(
      opacity: o.isDone ? 0.5 : 1,
      child: Tooltip(
        message:
            '${o.title}\n$time'
            '${o.location != null ? ' · ${o.location}' : ''}'
            '${o.instructor != null ? ' · ${o.instructor}' : ''}',
        waitDuration: const Duration(milliseconds: 400),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: Color.lerp(color, Colors.black, 0.35)!, width: 3),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(5, 2, 4, 2),
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  maxHeight: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.title,
                        maxLines: height >= 64 ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: foreground,
                          decoration: decoration,
                        ),
                      ),
                      if (height >= 34)
                        Text(
                          time,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: TextStyle(fontSize: 11, color: foreground.withValues(alpha: 0.85)),
                        ),
                      if (height >= 80 && o.location != null)
                        Text(
                          o.location!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: foreground.withValues(alpha: 0.85)),
                        ),
                      if (height >= 100 && o.instructor != null)
                        Text(
                          o.instructor!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: foreground.withValues(alpha: 0.85)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
