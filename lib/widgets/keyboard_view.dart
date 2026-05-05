import 'package:flutter/material.dart';

const int modifierLeftCtrl = 0x01;
const int modifierLeftShift = 0x02;
const int modifierLeftAlt = 0x04;
const int modifierLeftMeta = 0x08;

typedef KeyEventSender =
    Future<void> Function(int keyCode, bool keyDown, int modifiers);

class KeyboardView extends StatefulWidget {
  const KeyboardView({
    super.key,
    required this.onKeyEvent,
    required this.enabled,
    this.onTouchFeedback,
  });

  final KeyEventSender onKeyEvent;
  final bool enabled;
  final VoidCallback? onTouchFeedback;

  @override
  State<KeyboardView> createState() => _KeyboardViewState();
}

class _KeyboardViewState extends State<KeyboardView> {
  int _activeModifiers = 0;

  Future<void> _onKeyTap(_KeyboardKey key) async {
    if (!widget.enabled) {
      return;
    }

    widget.onTouchFeedback?.call();

    if (key.modifierMask != 0 && key.isModifierKey) {
      setState(() {
        if ((_activeModifiers & key.modifierMask) == key.modifierMask) {
          _activeModifiers &= ~key.modifierMask;
        } else {
          _activeModifiers |= key.modifierMask;
        }
      });
      await widget.onKeyEvent(0, true, _activeModifiers);
      return;
    }

    await widget.onKeyEvent(key.hidCode, true, _activeModifiers);
    await widget.onKeyEvent(key.hidCode, false, _activeModifiers);
  }

  bool _isModifierActive(_KeyboardKey key) {
    if (key.modifierMask == 0) {
      return false;
    }
    return (_activeModifiers & key.modifierMask) == key.modifierMask;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: _panelDecoration(),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final int rowCount = _keyboardRows.length;
          const double outerPadding = 10;
          const double rowSpacing = 5;

          final double usableHeight =
              constraints.maxHeight -
              (outerPadding * 2) -
              (rowSpacing * (rowCount - 1));
          final double keyHeight = (usableHeight / rowCount).clamp(30.0, 54.0);

          return Padding(
            padding: const EdgeInsets.all(outerPadding),
            child: Column(
              children: _keyboardRows.asMap().entries.map((entry) {
                final int rowIndex = entry.key;
                final List<_KeyboardKey> row = entry.value;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: rowIndex == rowCount - 1 ? 0 : rowSpacing,
                    ),
                    child: Row(
                      children: row.map((key) {
                        return Expanded(
                          flex: key.flex,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 1.8,
                            ),
                            child: _KeyCap(
                              keyData: key,
                              active: _isModifierActive(key),
                              enabled: widget.enabled,
                              height: keyHeight,
                              onTap: () => _onKeyTap(key),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }

  BoxDecoration _panelDecoration() {
    return BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFF202020), Color(0xFF090909)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      border: Border.all(color: const Color(0xFF313131), width: 1.2),
      boxShadow: const <BoxShadow>[
        BoxShadow(color: Colors.black87, offset: Offset(8, 8), blurRadius: 18),
      ],
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({
    required this.keyData,
    required this.active,
    required this.enabled,
    required this.height,
    required this.onTap,
  });

  final _KeyboardKey keyData;
  final bool active;
  final bool enabled;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double mainFont = height < 36
        ? 10
        : height < 46
        ? 11.5
        : 13;
    final double subFont = height < 36 ? 8 : 9;

    return SizedBox(
      height: height,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? onTap : null,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(
              colors: active
                  ? const <Color>[Color(0xFF585858), Color(0xFF2A2A2A)]
                  : const <Color>[Color(0xFF373737), Color(0xFF181818)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: active ? const Color(0xFF8A8A8A) : const Color(0xFF464646),
            ),
            boxShadow: <BoxShadow>[
              const BoxShadow(
                color: Colors.black87,
                offset: Offset(2, 2),
                blurRadius: 6,
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: active ? 0.15 : 0.07),
                offset: const Offset(-2, -2),
                blurRadius: 6,
              ),
            ],
          ),
          child: Center(
            child: keyData.subLabel == null
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        keyData.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: enabled ? Colors.white : Colors.white30,
                          fontWeight: FontWeight.w700,
                          fontSize: mainFont,
                        ),
                      ),
                    ),
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        keyData.subLabel!,
                        maxLines: 1,
                        style: TextStyle(
                          color: enabled ? Colors.white70 : Colors.white24,
                          fontSize: subFont,
                        ),
                      ),
                      Text(
                        keyData.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: enabled ? Colors.white : Colors.white30,
                          fontWeight: FontWeight.w700,
                          fontSize: mainFont,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _KeyboardKey {
  const _KeyboardKey(
    this.label,
    this.hidCode, {
    this.flex = 1,
    this.subLabel,
    this.modifierMask = 0,
    this.isModifierKey = false,
  });

  final String label;
  final int hidCode;
  final int flex;
  final String? subLabel;
  final int modifierMask;
  final bool isModifierKey;
}

const List<List<_KeyboardKey>> _keyboardRows = <List<_KeyboardKey>>[
  <_KeyboardKey>[
    _KeyboardKey('Esc', 41),
    _KeyboardKey('F1', 58),
    _KeyboardKey('F2', 59),
    _KeyboardKey('F3', 60),
    _KeyboardKey('F4', 61),
    _KeyboardKey('F5', 62),
    _KeyboardKey('F6', 63),
    _KeyboardKey('F7', 64),
    _KeyboardKey('F8', 65),
    _KeyboardKey('F9', 66),
    _KeyboardKey('F10', 67),
    _KeyboardKey('F11', 68),
    _KeyboardKey('F12', 69),
    _KeyboardKey('PrtSc', 70),
    _KeyboardKey('Ins', 73),
    _KeyboardKey('Del', 76),
  ],
  <_KeyboardKey>[
    _KeyboardKey('`', 53, subLabel: '~'),
    _KeyboardKey('1', 30, subLabel: '!'),
    _KeyboardKey('2', 31, subLabel: '@'),
    _KeyboardKey('3', 32, subLabel: '#'),
    _KeyboardKey('4', 33, subLabel: r'$'),
    _KeyboardKey('5', 34, subLabel: '%'),
    _KeyboardKey('6', 35, subLabel: '^'),
    _KeyboardKey('7', 36, subLabel: '&'),
    _KeyboardKey('8', 37, subLabel: '*'),
    _KeyboardKey('9', 38, subLabel: '('),
    _KeyboardKey('0', 39, subLabel: ')'),
    _KeyboardKey('-', 45, subLabel: '_'),
    _KeyboardKey('=', 46, subLabel: '+'),
    _KeyboardKey('Backspace', 42, flex: 2),
  ],
  <_KeyboardKey>[
    _KeyboardKey('Tab', 43, flex: 2),
    _KeyboardKey('Q', 20),
    _KeyboardKey('W', 26),
    _KeyboardKey('E', 8),
    _KeyboardKey('R', 21),
    _KeyboardKey('T', 23),
    _KeyboardKey('Y', 28),
    _KeyboardKey('U', 24),
    _KeyboardKey('I', 12),
    _KeyboardKey('O', 18),
    _KeyboardKey('P', 19),
    _KeyboardKey('[', 47, subLabel: '{'),
    _KeyboardKey(']', 48, subLabel: '}'),
    _KeyboardKey('\\', 49, subLabel: '|', flex: 2),
  ],
  <_KeyboardKey>[
    _KeyboardKey('Caps', 57, flex: 2),
    _KeyboardKey('A', 4),
    _KeyboardKey('S', 22),
    _KeyboardKey('D', 7),
    _KeyboardKey('F', 9),
    _KeyboardKey('G', 10),
    _KeyboardKey('H', 11),
    _KeyboardKey('J', 13),
    _KeyboardKey('K', 14),
    _KeyboardKey('L', 15),
    _KeyboardKey(';', 51, subLabel: ':'),
    _KeyboardKey('\'', 52, subLabel: '"'),
    _KeyboardKey('Enter', 40, flex: 3),
  ],
  <_KeyboardKey>[
    _KeyboardKey(
      'Shift',
      0,
      flex: 3,
      modifierMask: modifierLeftShift,
      isModifierKey: true,
    ),
    _KeyboardKey('Z', 29),
    _KeyboardKey('X', 27),
    _KeyboardKey('C', 6),
    _KeyboardKey('V', 25),
    _KeyboardKey('B', 5),
    _KeyboardKey('N', 17),
    _KeyboardKey('M', 16),
    _KeyboardKey(',', 54, subLabel: '<'),
    _KeyboardKey('.', 55, subLabel: '>'),
    _KeyboardKey('/', 56, subLabel: '?'),
    _KeyboardKey('UP', 82, flex: 2),
    _KeyboardKey(
      'Shift',
      0,
      flex: 2,
      modifierMask: modifierLeftShift,
      isModifierKey: true,
    ),
  ],
  <_KeyboardKey>[
    _KeyboardKey(
      'Ctrl',
      0,
      flex: 2,
      modifierMask: modifierLeftCtrl,
      isModifierKey: true,
    ),
    _KeyboardKey(
      'Win',
      0,
      flex: 2,
      modifierMask: modifierLeftMeta,
      isModifierKey: true,
    ),
    _KeyboardKey(
      'Alt',
      0,
      flex: 2,
      modifierMask: modifierLeftAlt,
      isModifierKey: true,
    ),
    _KeyboardKey('Space', 44, flex: 7),
    _KeyboardKey(
      'Alt',
      0,
      flex: 2,
      modifierMask: modifierLeftAlt,
      isModifierKey: true,
    ),
    _KeyboardKey('LEFT', 80),
    _KeyboardKey('DOWN', 81),
    _KeyboardKey('RIGHT', 79),
    _KeyboardKey('PgUp', 75),
    _KeyboardKey('PgDn', 78),
    _KeyboardKey('Home', 74),
    _KeyboardKey('End', 77),
  ],
];
