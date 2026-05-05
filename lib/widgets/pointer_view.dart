import 'dart:async';

import 'package:flutter/material.dart';

enum PointerCommand { up, down, left, right, back, forward }

class PointerView extends StatelessWidget {
  const PointerView({
    super.key,
    required this.onCommand,
    required this.onLeftButtonChanged,
    required this.onRightButtonChanged,
    required this.isLeftPressed,
    required this.isRightPressed,
  });

  final ValueChanged<PointerCommand> onCommand;
  final ValueChanged<bool> onLeftButtonChanged;
  final ValueChanged<bool> onRightButtonChanged;
  final bool isLeftPressed;
  final bool isRightPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: _panelDecoration(),
          child: const Column(
            children: <Widget>[
              Icon(Icons.air_rounded, color: Colors.white70, size: 44),
              SizedBox(height: 8),
              Text(
                'Pointer Mode (Air Mouse)',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 17,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Move phone in air to control cursor. Direction pad sends keyboard navigation.',
                style: TextStyle(color: Colors.white60),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 88,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _HoldButton(
                  label: 'Left Click',
                  icon: Icons.ads_click_rounded,
                  pressed: isLeftPressed,
                  onChanged: onLeftButtonChanged,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HoldButton(
                  label: 'Right Click',
                  icon: Icons.mouse,
                  pressed: isRightPressed,
                  onChanged: onRightButtonChanged,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: _panelDecoration(),
            child: Center(
              child: SizedBox(
                width: 260,
                height: 260,
                child: Stack(
                  children: <Widget>[
                    Align(
                      alignment: Alignment.topCenter,
                      child: _DirectionButton(
                        icon: Icons.keyboard_arrow_up_rounded,
                        onStep: () => onCommand(PointerCommand.up),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _DirectionButton(
                        icon: Icons.keyboard_arrow_left_rounded,
                        onStep: () => onCommand(PointerCommand.left),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _DirectionButton(
                        icon: Icons.keyboard_arrow_right_rounded,
                        onStep: () => onCommand(PointerCommand.right),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: _DirectionButton(
                        icon: Icons.keyboard_arrow_down_rounded,
                        onStep: () => onCommand(PointerCommand.down),
                      ),
                    ),
                    Align(
                      alignment: Alignment.center,
                      child: Container(
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: <Color>[
                              Color(0xFF2D2D2D),
                              Color(0xFF131313),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(color: const Color(0xFF474747)),
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: Colors.black87,
                              offset: Offset(4, 4),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.adjust_rounded,
                          color: Colors.white60,
                          size: 30,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 68,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _ActionButton(
                  label: 'Backward',
                  icon: Icons.arrow_back_rounded,
                  onTap: () => onCommand(PointerCommand.back),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionButton(
                  label: 'Forward',
                  icon: Icons.arrow_forward_rounded,
                  onTap: () => onCommand(PointerCommand.forward),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  BoxDecoration _panelDecoration() {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(22),
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFF252525), Color(0xFF0E0E0E)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF363636), width: 1.2),
      boxShadow: const <BoxShadow>[
        BoxShadow(color: Colors.black87, offset: Offset(7, 7), blurRadius: 14),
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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFF333333), Color(0xFF151515)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: const Color(0xFF4A4A4A)),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Colors.black87,
                offset: Offset(4, 4),
                blurRadius: 10,
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(icon, color: Colors.white70, size: 18),
              const SizedBox(width: 8),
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
      ),
    );
  }
}

class _DirectionButton extends StatefulWidget {
  const _DirectionButton({required this.icon, required this.onStep});

  final IconData icon;
  final VoidCallback onStep;

  @override
  State<_DirectionButton> createState() => _DirectionButtonState();
}

class _DirectionButtonState extends State<_DirectionButton> {
  Timer? _repeatTimer;
  bool _pressed = false;

  void _startRepeating() {
    widget.onStep();
    _repeatTimer = Timer.periodic(const Duration(milliseconds: 52), (_) {
      widget.onStep();
    });
    setState(() {
      _pressed = true;
    });
  }

  void _stopRepeating() {
    _repeatTimer?.cancel();
    _repeatTimer = null;
    if (mounted) {
      setState(() {
        _pressed = false;
      });
    }
  }

  @override
  void dispose() {
    _repeatTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _startRepeating(),
      onPointerUp: (_) => _stopRepeating(),
      onPointerCancel: (_) => _stopRepeating(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        width: 74,
        height: 74,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: _pressed
                ? const <Color>[Color(0xFF141414), Color(0xFF050505)]
                : const <Color>[Color(0xFF363636), Color(0xFF1A1A1A)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: _pressed ? const Color(0xFF8A8A8A) : const Color(0xFF505050),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: _pressed ? 0.9 : 0.8),
              offset: const Offset(4, 4),
              blurRadius: 10,
            ),
          ],
        ),
        child: Icon(widget.icon, color: Colors.white70, size: 36),
      ),
    );
  }
}

class _HoldButton extends StatelessWidget {
  const _HoldButton({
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
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: pressed
                ? const <Color>[Color(0xFF111111), Color(0xFF050505)]
                : const <Color>[Color(0xFF333333), Color(0xFF171717)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(
            color: pressed ? const Color(0xFF909090) : const Color(0xFF474747),
          ),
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
