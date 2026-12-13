import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../theme/loratone_entry_colors.dart';
import 'aqua.dart';
import 'gate_challenge_card.dart';
import 'gate_controller.dart';
import 'gate_state.dart';

export 'gate_challenge_card.dart' show GateChallengeCard;
export 'gate_controller.dart' show GateController;
export 'gate_lockout.dart' show GateLockout;
export 'gate_state.dart'
    show GateState, GateChallenging, GateLocked, GatePassed, GateCancelled;

class ParentalGate {
  ParentalGate._();

  static const solveSeconds = 30;

  static Future<bool> verify(BuildContext context) async {
    final controller = GateController();
    try {
      return await showDialog<bool>(
            context: context,
            barrierDismissible: false,
            barrierColor: LoratoneEntryColors.ink.withValues(alpha: .52),
            builder: (_) => _GateSheet(controller: controller),
          ) ??
          false;
    } finally {
      controller.dispose();
    }
  }
}

class _GateSheet extends StatefulWidget {
  const _GateSheet({required this.controller});

  final GateController controller;

  @override
  State<_GateSheet> createState() => _GateSheetState();
}

class _GateSheetState extends State<_GateSheet> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onStateChanged);
  }

  void _onStateChanged() {
    final state = widget.controller.value;
    if (state is GatePassed && mounted) {
      Navigator.of(context).pop(true);
    } else if (state is GateCancelled && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
      child: Dialog(
        insetPadding: const EdgeInsets.all(16),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: SingleChildScrollView(
          child: GateChallengeCard(
            controller: widget.controller,
            header: const AquaEmblem(
              CupertinoIcons.lock_shield_fill,
              mint: true,
            ),
            title: 'Grown-ups only',
            onCancel: widget.controller.cancel,
          ),
        ),
      ),
    );
  }
}
