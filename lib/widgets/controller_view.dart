import 'dart:math' as math;

import 'package:flutter/material.dart';

enum ControllerDigital { up, down, left, right, l1, r1 }

enum ControllerAction { a, b, x, y, start, select }

class ControllerView extends StatelessWidget {
  const ControllerView({
    super.key,
    required this.enabled,
    required this.onDigitalChanged,
    required this.onActionTap,
  });

  final bool enabled;
  final void Function(ControllerDigital control, bool pressed) onDigitalChanged;
  final ValueChanged<ControllerAction> onActionTap;
  
  @override
  Widget build(BuildContext context) {
    
    return Container(
      decoration: _panelDecoration(),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Expanded(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                // Base design size: placements are defined for this width.
                const double baseShellWidth = 760.0;
                final bool isLandscape =
                    constraints.maxWidth > constraints.maxHeight;
                final double canvasAspectRatio = isLandscape ? 2.0 : 2.28;
                final double baseShellHeight =
                    baseShellWidth / canvasAspectRatio;

                final double maxWidth = math.min(constraints.maxWidth, 980);
                final double maxHeight = constraints.maxHeight;

                double scale = math.min(
                  maxWidth / baseShellWidth,
                  maxHeight / baseShellHeight,
                );
                if (scale.isNaN || scale <= 0) {
                  scale = 1.0;
                }
                // Do not upscale beyond the base design.
                scale = math.min(scale, 1.0);

                final double shellWidth = baseShellWidth * scale;
                final double shellHeight = baseShellHeight * scale;

                return Center(
                  child: SizedBox(
                    width: shellWidth,
                    height: shellHeight,
                    child: _GamepadShell(
                      enabled: enabled,
                      onDigitalChanged: onDigitalChanged,
                      onActionTap: onActionTap,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _panelDecoration() {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFF242424), Color(0xFF0A0A0A)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF373737), width: 1.2),
      boxShadow: const <BoxShadow>[
        BoxShadow(color: Colors.black87, offset: Offset(8, 8), blurRadius: 18),
      ],
    );
  }
}


class _GamepadShell extends StatelessWidget {
  const _GamepadShell({
    required this.enabled,
    required this.onDigitalChanged,
    required this.onActionTap,
  });

  final bool enabled;
  final void Function(ControllerDigital control, bool pressed) onDigitalChanged;
  final ValueChanged<ControllerAction> onActionTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth;
        final double height = constraints.maxHeight;
        final bool isLandscape = width > height;
        final bool compact = width < 640 || height < 280;

        
        final double clusterMax = math.min(
          width * (isLandscape ? 0.7 : 0.76),
          height * (compact ? 0.7 : 0.76),
        );
        final double centerWidth = width * (isLandscape ? 0.22 : 0.20);
        final double sectionGap = compact ? 8 : 12;
        final double shoulderHeight = compact ? 38 : 44;
        final bool showSticks = height > 240;

        return Column(
          
              children: <Widget>[
                // Top row: L1 / R1
                SizedBox(
                  height: shoulderHeight,
                  child: Row(
                    mainAxisSize: MainAxisSize.max,
                    spacing: centerWidth,
                    children: <Widget>[
                      Expanded(
                        child: _HoldButton(
                          label: 'L1',
                          enabled: enabled,
                          onChanged: (bool pressed) =>
                              onDigitalChanged(ControllerDigital.l1, pressed),
                        ),
                      ),
                      Expanded(
                        child: _HoldButton(
                          label: 'R1',
                          enabled: enabled,
                          onChanged: (bool pressed) =>
                              onDigitalChanged(ControllerDigital.r1, pressed),
                        ),
                      ),
                    ],
                  ),
                ),
                // Middle: DPad | CenterControls | FaceButtons
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    spacing: sectionGap,
                    children: <Widget>[
                      Flexible(
                        flex: 3,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: clusterMax,
                              maxHeight: clusterMax,
                            ),
                            child: _DPad(
                              enabled: enabled,
                              onChanged: onDigitalChanged,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: sectionGap),
                      Flexible(
                        flex: 2,
                        child: Center(
                          child: SizedBox(
                            width: centerWidth,
                            child: _CenterControls(
                              enabled: enabled,
                              onActionTap: onActionTap,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: sectionGap),
                      Flexible(
                        flex: 3,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: clusterMax,
                              maxHeight: clusterMax,
                            ),
                            child: _FaceButtons(
                              enabled: enabled,
                              onActionTap: onActionTap,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (showSticks) ...<Widget>[
                  SizedBox(height: sectionGap),
                  // Bottom: Analog sticks
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      SizedBox(
                        width: math.min(clusterMax * 0.9, width * 0.3),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: IgnorePointer(
                            child: _AnalogStick(enabled: enabled),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: math.min(clusterMax * 0.9, width * 0.3),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: IgnorePointer(
                            child: _AnalogStick(enabled: enabled),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
        
        );
      },
    );
  }
}

class _DPad extends StatelessWidget {
  const _DPad({required this.enabled, required this.onChanged});

  final bool enabled;
  final void Function(ControllerDigital control, bool pressed) onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      
      decoration: _clusterDecoration(),
      child: Center(
        
        child: FractionallySizedBox(
          widthFactor: 0.9,
          heightFactor: 0.9,
          child: Stack(
            children: <Widget>[
              Align(
                alignment: Alignment.topCenter,
                child: _HoldIconButton(
                  icon: Icons.keyboard_arrow_up_rounded,
                  enabled: enabled,
                  onChanged: (bool pressed) =>
                      onChanged(ControllerDigital.up, pressed),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: _HoldIconButton(
                  icon: Icons.keyboard_arrow_left_rounded,
                  enabled: enabled,
                  onChanged: (bool pressed) =>
                      onChanged(ControllerDigital.left, pressed),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: _HoldIconButton(
                  icon: Icons.keyboard_arrow_right_rounded,
                  enabled: enabled,
                  onChanged: (bool pressed) =>
                      onChanged(ControllerDigital.right, pressed),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: _HoldIconButton(
                  icon: Icons.keyboard_arrow_down_rounded,
                  enabled: enabled,
                  onChanged: (bool pressed) =>
                      onChanged(ControllerDigital.down, pressed),
                ),
              ),
              Align(
                alignment: Alignment.center,
                child: LayoutBuilder(
                  builder: (context, c) {
                    final double size =
                        (c.maxWidth.isFinite && c.maxHeight.isFinite)
                        ? math.min(52, math.min(c.maxWidth, c.maxHeight) * 0.45)
                        : 52;
                    return Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: <Color>[Color(0xFF2C2C2C), Color(0xFF141414)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        border: Border.all(color: const Color(0xFF4F4F4F)),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: Colors.black87,
                            offset: Offset(3, 3),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),

    );
  }
}

class _FaceButtons extends StatelessWidget {
  const _FaceButtons({required this.enabled, required this.onActionTap});

  final bool enabled;
  final ValueChanged<ControllerAction> onActionTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _clusterDecoration(),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.9,
          heightFactor: 0.9,
          child: Stack(
            children: <Widget>[
              Align(
                alignment: Alignment.topCenter,
                child: _ActionCircle(
                  label: 'Y',
                  color: const Color(0xFFE4C94B),
                  enabled: enabled,
                  onTap: () => onActionTap(ControllerAction.y),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: _ActionCircle(
                  label: 'X',
                  color: const Color(0xFF4F9DFF),
                  enabled: enabled,
                  onTap: () => onActionTap(ControllerAction.x),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: _ActionCircle(
                  label: 'B',
                  color: const Color(0xFFFF6A66),
                  enabled: enabled,
                  onTap: () => onActionTap(ControllerAction.b),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: _ActionCircle(
                  label: 'A',
                  color: const Color(0xFF59D97B),
                  enabled: enabled,
                  onTap: () => onActionTap(ControllerAction.a),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenterControls extends StatelessWidget {
  const _CenterControls({required this.enabled, required this.onActionTap});

  final bool enabled;
  final ValueChanged<ControllerAction> onActionTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFF1A1A1A), Color(0xFF0C0C0C)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            border: Border.all(color: const Color(0xFF363636)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _TapPill(
                label: 'Select',
                enabled: enabled,
                onTap: () => onActionTap(ControllerAction.select),
              ),
              const SizedBox(height: 8),
              _TapPill(
                label: 'Start',
                enabled: enabled,
                onTap: () => onActionTap(ControllerAction.start),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'D-pad + ABXY',
          style: TextStyle(
            color: enabled ? Colors.white60 : Colors.white30,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _AnalogStick extends StatelessWidget {
  const _AnalogStick({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final double size = (c.maxWidth.isFinite && c.maxHeight.isFinite)
            ? math.min(74, math.min(c.maxWidth, c.maxHeight))
            : 74;
        final double knob = math.max(10, size * 0.4);
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: enabled
                  ? const <Color>[Color(0xFF232323), Color(0xFF0F0F0F)]
                  : const <Color>[Color(0xFF171717), Color(0xFF0B0B0B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: const Color(0xFF3F3F3F)),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Colors.black87,
                offset: Offset(4, 4),
                blurRadius: 8,
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: knob,
              height: knob,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: enabled
                    ? const Color(0xFF616161)
                    : const Color(0xFF3D3D3D),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.label,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        if (enabled) onChanged(true);
      },
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: LayoutBuilder(
        builder: (context, c) {
          final double h = (c.maxHeight.isFinite)
              ? math.min(44, c.maxHeight)
              : 44;
          final double fontSize = math.max(10, h * 0.42);
          return Container(
            height: h,
            decoration: _buttonDecoration(enabled: enabled, round: 12),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: enabled ? Colors.white70 : Colors.white24,
                  fontWeight: FontWeight.w700,
                  fontSize: fontSize,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HoldIconButton extends StatelessWidget {
  const _HoldIconButton({
    required this.icon,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        if (enabled) {
          onChanged(true);
        }
      },
      onPointerUp: (_) => onChanged(false),
      onPointerCancel: (_) => onChanged(false),
      child: LayoutBuilder(
        builder: (context, c) {
          final double size = (c.maxWidth.isFinite && c.maxHeight.isFinite)
              ? math.min(50, math.min(c.maxWidth, c.maxHeight))
              : 50;
          final double iconSize = math.max(18, size * 0.55);
          return Container(
            width: size,
            height: size,
            decoration: _buttonDecoration(enabled: enabled, circular: true),
            child: Icon(
              icon,
              size: iconSize,
              color: enabled ? Colors.white70 : Colors.white24,
            ),
          );
        },
      ),
    );
  }
}

class _ActionCircle extends StatelessWidget {
  const _ActionCircle({
    required this.label,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? onTap : null,
        child: LayoutBuilder(
          builder: (context, c) {
            final double size = (c.maxWidth.isFinite && c.maxHeight.isFinite)
                ? math.min(62, math.min(c.maxWidth, c.maxHeight) * 0.4)
                : 62;
            final double fontSize = math.max(10, size * 0.28);
            return Ink(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: enabled
                      ? <Color>[
                          Color.alphaBlend(
                            Colors.white.withValues(alpha: 0.16),
                            color,
                          ),
                          Color.alphaBlend(
                            Colors.black.withValues(alpha: 0.38),
                            color,
                          ),
                        ]
                      : const <Color>[Color(0xFF2A2A2A), Color(0xFF131313)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                border: Border.all(
                  color: enabled
                      ? Colors.white.withValues(alpha: 0.26)
                      : const Color(0xFF2E2E2E),
                ),
                boxShadow: const <BoxShadow>[
                  BoxShadow(
                    color: Colors.black87,
                    offset: Offset(3, 3),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    color: enabled ? Colors.white : Colors.white24,
                    fontWeight: FontWeight.w900,
                    fontSize: fontSize,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TapPill extends StatelessWidget {
  const _TapPill({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: enabled ? onTap : null,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: _buttonDecoration(enabled: enabled, round: 999),
          child: Text(
            label,
            style: TextStyle(
              color: enabled ? Colors.white70 : Colors.white24,
              fontWeight: FontWeight.w700,
              fontSize: 10,
            ),
          ),
        ),
      ),
    );
  }
}



BoxDecoration _clusterDecoration() {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(18),
    gradient: const LinearGradient(
      colors: <Color>[Color(0xFF171717), Color(0xFF090909)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    border: Border.all(color: const Color(0xFF343434)),
    boxShadow: const <BoxShadow>[
      BoxShadow(color: Colors.black87, offset: Offset(5, 5), blurRadius: 11),
    ],
  );
}

BoxDecoration _buttonDecoration({
  required bool enabled,
  bool circular = false,
  double round = 14,
}) {
  return BoxDecoration(
    shape: circular ? BoxShape.circle : BoxShape.rectangle,
    borderRadius: circular ? null : BorderRadius.circular(round),
    gradient: LinearGradient(
      colors: enabled
          ? const <Color>[Color(0xFF373737), Color(0xFF161616)]
          : const <Color>[Color(0xFF252525), Color(0xFF0F0F0F)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    border: Border.all(
      color: enabled ? const Color(0xFF505050) : const Color(0xFF2F2F2F),
    ),
    boxShadow: const <BoxShadow>[
      BoxShadow(color: Colors.black87, offset: Offset(3, 3), blurRadius: 8),
    ],
  );
}
