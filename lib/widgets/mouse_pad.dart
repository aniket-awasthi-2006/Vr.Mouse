import 'package:flutter/material.dart';

class MousePad extends StatefulWidget {
  const MousePad({
    super.key,
    required this.onLeftButtonChanged,
    required this.onRightButtonChanged,
    required this.onScrollTick,
    required this.isLeftPressed,
    required this.isRightPressed,
    this.helperText = 'Move phone or swipe',
  });

  final ValueChanged<bool> onLeftButtonChanged;
  final ValueChanged<bool> onRightButtonChanged;
  final ValueChanged<int> onScrollTick;
  final bool isLeftPressed;
  final bool isRightPressed;
  final String helperText;

  @override
  State<MousePad> createState() => _MousePadState();
}

class _MousePadState extends State<MousePad> {
  static const double _scrollStepPixels = 12;
  double _scrollAccumulator = 0;

  void _onScrollDrag(DragUpdateDetails details) {
    _scrollAccumulator += details.delta.dy;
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
          flex: 5,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(6),
            decoration: _panelDecoration(pressed: false),
            child: Column(
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.only(top: 6, bottom: 8),
                  child: Text(
                    'Clicks + Scroll',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: _MouseButton(
                          label: 'Left Click',
                          pressed: widget.isLeftPressed,
                          icon: Icons.ads_click_rounded,
                          onChanged: widget.onLeftButtonChanged,
                        ),
                      ),
                      Container(
                        width: 76,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: _panelDecoration(pressed: false),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onVerticalDragUpdate: _onScrollDrag,
                          onVerticalDragEnd: (_) => _scrollAccumulator = 0,
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Icon(
                                Icons.keyboard_arrow_up,
                                color: Colors.white70,
                              ),
                              Text(
                                'Scroll',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12,
                                ),
                              ),
                              Icon(
                                Icons.keyboard_arrow_down,
                                color: Colors.white70,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: _MouseButton(
                          label: 'Right Click',
                          pressed: widget.isRightPressed,
                          icon: Icons.mouse,
                          onChanged: widget.onRightButtonChanged,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 6,
          child: Container(
            decoration: _panelDecoration(pressed: false),
            child: const IgnorePointer(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.mouse_rounded, size: 56, color: Colors.white70),
                    SizedBox(height: 12),
                    Text(
                      'Hand Rest Area',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No input is captured here.',
                      style: TextStyle(color: Colors.white54),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  BoxDecoration _panelDecoration({required bool pressed}) {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(
        colors: pressed
            ? const <Color>[Color(0xFF111111), Color(0xFF050505)]
            : const <Color>[Color(0xFF232323), Color(0xFF0D0D0D)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF333333), width: 1.2),
      boxShadow: <BoxShadow>[
        const BoxShadow(
          color: Colors.black87,
          offset: Offset(6, 6),
          blurRadius: 14,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: pressed ? 0.05 : 0.08),
          offset: const Offset(-3, -3),
          blurRadius: 10,
        ),
      ],
    );
  }
}

class _MouseButton extends StatelessWidget {
  const _MouseButton({
    required this.label,
    required this.icon,
    required this.pressed,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final bool pressed;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onChanged(true),
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: pressed
                ? const <Color>[Color(0xFF0E0E0E), Color(0xFF030303)]
                : const <Color>[Color(0xFF2B2B2B), Color(0xFF121212)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: pressed ? const Color(0xFF4A4A4A) : const Color(0xFF3A3A3A),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: pressed ? 0.65 : 0.75),
              offset: const Offset(6, 6),
              blurRadius: pressed ? 8 : 12,
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: pressed ? 0.05 : 0.1),
              offset: const Offset(-3, -3),
              blurRadius: 10,
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              icon,
              color: pressed ? Colors.white : Colors.white70,
              size: 24,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: pressed ? Colors.white : Colors.white70,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
