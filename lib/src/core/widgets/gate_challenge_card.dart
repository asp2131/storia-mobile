import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/loratone_entry_colors.dart';
import 'aqua.dart';
import 'gate_controller.dart';
import 'gate_state.dart';

String _formatCountdown(int totalSeconds) {
  final m = totalSeconds ~/ 60;
  final s = totalSeconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

class GateChallengeCard extends StatefulWidget {
  const GateChallengeCard({
    super.key,
    required this.controller,
    required this.header,
    required this.title,
    this.showCancel = true,
    this.onCancel,
  });

  final GateController controller;
  final Widget header;
  final String title;
  final bool showCancel;
  final VoidCallback? onCancel;

  @override
  State<GateChallengeCard> createState() => _GateChallengeCardState();
}

class _GateChallengeCardState extends State<GateChallengeCard> {
  final _inputController = TextEditingController();
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _inputController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submit() {
    widget.controller.submitAnswer(_inputController.text);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final state = widget.controller.value;
        return AquaWindow(
          title: 'Parent check',
          onClose: widget.showCancel ? widget.onCancel : null,
          child: switch (state) {
            GateChallenging() => _buildChallenge(context, state),
            GateLocked() => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AquaEmblem(CupertinoIcons.lock_fill, mint: true),
                Text(
                  'Please wait',
                  style: aquaText(size: 28, weight: FontWeight.bold),
                ),
                Text('Please try again in', style: aquaText()),
                Text(
                  _formatCountdown(state.lockoutSecondsLeft),
                  style: aquaText(size: 24, weight: FontWeight.bold),
                ),
                if (widget.showCancel)
                  TextButton(
                    onPressed: widget.onCancel,
                    child: const Text('Cancel'),
                  ),
              ],
            ),
            GatePassed() || GateCancelled() => const SizedBox.shrink(),
          },
        );
      },
    );
  }

  Widget _buildChallenge(BuildContext context, GateChallenging state) {
    final color = state.solveSecondsLeft <= 10
        ? LoratoneEntryColors.coral
        : LoratoneEntryColors.deepMint;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        widget.header,
        const SizedBox(height: 14),
        Text(
          widget.title,
          style: aquaText(size: 28, weight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        Text(
          state.question,
          style: aquaText(height: 1.45, color: LoratoneEntryColors.inkMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: 116,
          child: TextField(
            controller: _inputController,
            focusNode: _focusNode,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            textAlign: TextAlign.center,
            style: aquaText(
              size: 20,
              weight: FontWeight.bold,
            ).copyWith(letterSpacing: 4),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              hintText: '???',
              contentPadding: const EdgeInsets.all(10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(9),
                borderSide: const BorderSide(
                  color: LoratoneEntryColors.deepMint,
                  width: 2,
                ),
              ),
            ),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            onChanged: (_) {
              if (state.error != null) widget.controller.clearError();
            },
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(CupertinoIcons.timer, color: color, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: SizedBox(
                width: 94,
                child: LinearProgressIndicator(
                  value:
                      state.solveSecondsLeft / widget.controller.solveSeconds,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(6),
                  backgroundColor: LoratoneEntryColors.line,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              _formatCountdown(state.solveSecondsLeft),
              style: aquaText(size: 14, color: color),
            ),
          ],
        ),
        if (state.error != null)
          Text(
            state.error!,
            textAlign: TextAlign.center,
            style: aquaText(size: 14, color: LoratoneEntryColors.coral),
          ),
        const SizedBox(height: 20),
        OverflowBar(
          alignment: MainAxisAlignment.center,
          spacing: 10,
          overflowSpacing: 8,
          overflowAlignment: OverflowBarAlignment.center,
          children: [
            if (widget.showCancel)
              SizedBox(
                width: 114,
                child: AquaButton(
                  label: 'Cancel',
                  secondary: true,
                  onPressed: widget.onCancel,
                ),
              ),
            SizedBox(
              width: 132,
              child: AquaButton(label: 'Continue', onPressed: _submit),
            ),
          ],
        ),
      ],
    );
  }
}
