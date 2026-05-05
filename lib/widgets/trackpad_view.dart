import 'package:flutter/material.dart';

class TrackpadView extends StatefulWidget {
  const TrackpadView({
    super.key,
    required this.onMove,
    required this.onScrollTick,
    required this.onLeftClick,
    required this.onRightClick,
    required this.onLeftDragHoldChanged,
    required this.isLeftDragging,
  });

  final void Function(int dx, int dy) onMove;
  final ValueChanged<int> onScrollTick;
  final VoidCallback onLeftClick;
  final VoidCallback onRightClick;
  final ValueChanged<bool> onLeftDragHoldChanged;
  final bool isLeftDragging;

  @override
  State<TrackpadView> createState() => _TrackpadViewState();
}

class _TrackpadViewState extends State<TrackpadView> {
  static const double _scrollStepPixels = 16;
  double _scrollAccumulator = 0;
  bool _isDragHolding = false;
  Offset? _lastScaleFocalPoint;
  Offset? _lastDragPosition;

  void _emitScrollFromDelta(double dy) {
    _scrollAccumulator += dy;
    while (_scrollAccumulator.abs() >= _scrollStepPixels) {
      final int tick = _scrollAccumulator > 0 ? -1 : 1;
      widget.onScrollTick(tick);
      _scrollAccumulator += tick > 0 ? _scrollStepPixels : -_scrollStepPixels;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Expanded(
          child: Container(
            decoration: _panelDecoration(inset: true),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onLeftClick,
              onDoubleTap: () {
                widget.onLeftClick();
                widget.onLeftClick();
              },
              onSecondaryTap: widget.onRightClick,
              onLongPressStart: (LongPressStartDetails details) {
                _lastDragPosition = details.localPosition;
                _isDragHolding = true;
                widget.onLeftDragHoldChanged(true);
              },
              onLongPressMoveUpdate: (LongPressMoveUpdateDetails details) {
                final Offset? lastPos = _lastDragPosition;
                if (lastPos == null) {
                  return;
                }
                final Offset delta = details.localPosition - lastPos;
                _lastDragPosition = details.localPosition;
                widget.onMove(delta.dx.round(), delta.dy.round());
              },
              onLongPressEnd: (_) {
                _lastDragPosition = null;
                _isDragHolding = false;
                widget.onLeftDragHoldChanged(false);
              },
              onScaleStart: (ScaleStartDetails details) {
                _lastScaleFocalPoint = details.focalPoint;
              },
              onScaleUpdate: (ScaleUpdateDetails details) {
                if (_isDragHolding) {
                  return;
                }

                final Offset? previous = _lastScaleFocalPoint;
                if (previous == null) {
                  _lastScaleFocalPoint = details.focalPoint;
                  return;
                }

                final Offset delta = details.focalPoint - previous;
                _lastScaleFocalPoint = details.focalPoint;

                if (details.pointerCount < 2) {
                  final int dx = (delta.dx * 1.2).round();
                  final int dy = (delta.dy * 1.2).round();
                  if (dx != 0 || dy != 0) {
                    widget.onMove(dx, dy);
                  }
                  return;
                }

                _emitScrollFromDelta(delta.dy);
              },
              onScaleEnd: (_) {
                _lastScaleFocalPoint = null;
                _scrollAccumulator = 0;
              },
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.touch_app_rounded,
                      size: 64,
                      color: widget.isLeftDragging
                          ? Colors.lightBlueAccent
                          : Colors.white70,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Trackpad Mode',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.isLeftDragging
                          ? 'Drag active: move finger to drag'
                          : 'Tap: left click, Two-finger swipe: scroll, Long press + move: drag',
                      style: const TextStyle(color: Colors.white60),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 84,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _ActionButton(
                  label: 'Left Click',
                  icon: Icons.ads_click_rounded,
                  onTap: widget.onLeftClick,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionButton(
                  label: 'Right Click',
                  icon: Icons.mouse,
                  onTap: widget.onRightClick,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  BoxDecoration _panelDecoration({required bool inset}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: LinearGradient(
        colors: inset
            ? const <Color>[Color(0xFF0E0E0E), Color(0xFF050505)]
            : const <Color>[Color(0xFF272727), Color(0xFF101010)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF343434), width: 1.2),
      boxShadow: <BoxShadow>[
        const BoxShadow(
          color: Colors.black87,
          offset: Offset(8, 8),
          blurRadius: 16,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: inset ? 0.03 : 0.08),
          offset: const Offset(-3, -3),
          blurRadius: 10,
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: <Color>[Color(0xFF303030), Color(0xFF151515)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xFF464646)),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Colors.black87,
              offset: Offset(5, 5),
              blurRadius: 10,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, color: Colors.white70),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
