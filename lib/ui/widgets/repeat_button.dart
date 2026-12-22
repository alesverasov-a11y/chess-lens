import 'dart:async';

import 'package:material_ui/material_ui.dart';

const Duration repeatDelay = Duration(milliseconds: 400);
const Duration repeatInterval = Duration(milliseconds: 110);

class RepeatIconButton extends StatefulWidget {
  const RepeatIconButton({
    super.key,
    required this.icon,
    required this.onStep,
    this.iconSize = 24,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onStep;
  final double iconSize;
  final String? tooltip;

  @override
  State<RepeatIconButton> createState() => _RepeatIconButtonState();
}

class _RepeatIconButtonState extends State<RepeatIconButton> {
  Timer? _delay;
  Timer? _repeat;

  void _start() {
    _stop();
    widget.onStep();
    _delay = Timer(repeatDelay, () {
      _repeat = Timer.periodic(repeatInterval, (_) => widget.onStep());
    });
  }

  void _stop() {
    _delay?.cancel();
    _repeat?.cancel();
    _delay = null;
    _repeat = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final button = InkResponse(
      radius: widget.iconSize,
      onTapDown: (_) => _start(),
      onTapUp: (_) => _stop(),
      onTapCancel: _stop,
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(widget.icon, size: widget.iconSize),
      ),
    );
    final tooltip = widget.tooltip;
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }
}
