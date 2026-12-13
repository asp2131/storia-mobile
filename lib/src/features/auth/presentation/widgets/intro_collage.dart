import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/loratone_entry_colors.dart';
import '../../../../core/widgets/aqua.dart';

typedef _C = LoratoneEntryColors;

/// Artwork is positioned in the 366-point design canvas. The player and
/// all reading text live outside it so they retain their system text scale.
class IntroCollage extends StatelessWidget {
  const IntroCollage({super.key});
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 366 / 372,
    child: FittedBox(
      child: SizedBox(
        width: 366,
        height: 372,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              top: 0,
              left: 0,
              width: 366,
              height: 430,
              child: IgnorePointer(
                child: SvgPicture.asset('assets/images/intro/doodles.svg'),
              ),
            ),
            const Positioned(
              left: 123,
              top: 14,
              child: _Piece(
                'unicorn.webp',
                'Unicorn hat sketch',
                82,
                98,
                .16,
                tape: _C.sun,
              ),
            ),
            const Positioned(
              left: 14,
              top: 26,
              child: _Piece(
                'runner.png',
                'Hat Trickster running',
                121,
                109,
                -.085,
                window: true,
              ),
            ),
            const Positioned(
              right: 0,
              top: 19,
              child: _Piece(
                'cloud.png',
                'Reading on a cloud',
                147,
                131,
                .085,
                crop: Rect.fromLTWH(-31, -9, 280, 210),
              ),
            ),
            const Positioned(
              left: 13,
              top: 230,
              child: _Piece(
                'photo.webp',
                'Hat Trickster on a tablet',
                137,
                120,
                .05,
                window: true,
              ),
            ),
            const Positioned(
              left: 119,
              top: 241,
              child: _Piece(
                'heart.webp',
                'Pink heart sketch',
                83,
                115,
                -.15,
                tape: _C.mint,
              ),
            ),
            const Positioned(
              right: 6,
              top: 201,
              child: _Piece(
                'comic.webp',
                'Hat Trickster characters',
                139,
                174,
                .07,
                crop: Rect.fromLTWH(-20, -43, 178, 252),
              ),
            ),
            const Positioned(left: 31, top: 149, child: CoralHead(size: 48)),
            Positioned(
              left: 90,
              top: 143,
              width: 208,
              height: 59,
              child: FittedBox(
                child: Text(
                  'Loratone',
                  textScaler: TextScaler.noScaling,
                  style: aquaText(
                    size: 54,
                    weight: FontWeight.w700,
                    height: 1.1,
                  ).copyWith(letterSpacing: -2.5),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Piece extends StatelessWidget {
  const _Piece(
    this.file,
    this.label,
    this.width,
    this.height,
    this.angle, {
    this.window = false,
    this.tape,
    this.crop,
  });
  final String file, label;
  final double width, height, angle;
  final bool window;
  final Color? tape;
  final Rect? crop;
  String get asset => 'assets/images/intro/$file';

  Widget _art() {
    final region = crop;
    if (region != null) {
      return ClipRect(
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: region,
              child: Image.asset(asset, fit: BoxFit.fill),
            ),
          ],
        ),
      );
    }
    return SizedBox.expand(child: Image.asset(asset, fit: BoxFit.cover));
  }

  void _preview(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        child: SingleChildScrollView(
          child: AquaWindow(
            title: 'Preview',
            onClose: () => Navigator.pop(ctx),
            child: InteractiveViewer(
              maxScale: 4,
              child: AspectRatio(
                aspectRatio: width / height,
                child: crop == null
                    ? Image.asset(
                        asset,
                        fit: BoxFit.contain,
                        semanticLabel: label,
                      )
                    : FittedBox(
                        child: SizedBox(
                          width: width,
                          height: height,
                          child: _art(),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tint = tape;
    return Transform.rotate(
      angle: angle,
      child: Semantics(
        button: true,
        label: 'Preview $label',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: () => _preview(context),
          behavior: HitTestBehavior.opaque,
          child: SizedBox(
            width: width,
            height: height,
            child: file == 'comic.webp'
                // Use the transparent thumbnail on the dotted canvas and the
                // original full illustration in the zoomable preview.
                ? Image.asset(
                    'assets/images/library/duo.png',
                    fit: BoxFit.contain,
                  )
                : crop != null
                ? _art()
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: Container(
                          padding: window
                              ? const EdgeInsets.fromLTRB(4, 17, 4, 4)
                              : const EdgeInsets.fromLTRB(3, 3, 3, 7),
                          decoration: BoxDecoration(
                            color: _C.surface,
                            gradient: window ? _C.silver : null,
                            borderRadius: BorderRadius.circular(window ? 8 : 2),
                            border: window
                                ? Border.all(color: _C.inkMuted)
                                : null,
                            boxShadow: _C.shadow,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(window ? 4 : 0),
                            child: ColoredBox(
                              color: window ? _C.foam : _C.surface,
                              child: _art(),
                            ),
                          ),
                        ),
                      ),
                      if (window)
                        const Positioned(
                          left: 6,
                          top: 5,
                          child: AquaLights(diameter: 7),
                        ),
                      if (tint != null)
                        Positioned(
                          left: width * .24,
                          top: -5,
                          child: Transform.rotate(
                            angle: -.09,
                            child: Container(
                              width: width * .52,
                              height: 13,
                              color: tint.withValues(alpha: .68),
                            ),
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
