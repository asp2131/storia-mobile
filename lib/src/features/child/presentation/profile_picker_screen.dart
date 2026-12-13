import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/loratone_entry_colors.dart';
import '../../../core/theme/storia_spacing.dart';
import '../../../core/widgets/aqua.dart';
import '../../../routing/journey/journey_actions.dart';
import '../data/child_profile_providers.dart';
import '../domain/child_profile.dart';
import 'add_child_screen.dart';

typedef _C = LoratoneEntryColors;

class ProfilePickerScreen extends ConsumerWidget {
  const ProfilePickerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(childProfilesProvider);
    final activeId = ref.watch(activeChildProfileIdProvider);
    final selectionState = ref.watch(activeChildProfileIdStateProvider);

    // A parent with no readers yet goes straight into onboarding. Require a
    // settled AsyncData: right after sign-in this provider reloads while still
    // carrying the signed-out `[]` as its previous value, and `valueOrNull`
    // would flash onboarding before the real profiles arrive.
    if (profiles case AsyncData(:final value, isLoading: false)
        when value.isEmpty) {
      return const AddChildScreen(isFirstReader: true);
    }

    return Scaffold(
      backgroundColor: _C.desktop,
      body: Column(
        children: [
          const _PickerHeader(),
          Expanded(
            child: AquaPaper(
              dotted: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [
                      _C.foam,
                      _C.foam.withValues(alpha: 0),
                      _C.butter.withValues(alpha: 0),
                      _C.butter,
                    ],
                    stops: const [0, .32, .68, 1],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: RefreshIndicator(
                    onRefresh: () => ref.refresh(childProfilesProvider.future),
                    child: profiles.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, _) => ListView(
                        padding: const EdgeInsets.all(StoriaSpacing.xl),
                        children: [
                          const SizedBox(height: 80),
                          Center(
                            child: AquaWindow(
                              title: 'Could not load child profiles',
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$error',
                                    style: aquaText(),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: StoriaSpacing.lg),
                                  AquaButton(
                                    label: 'Try Again',
                                    onPressed: () =>
                                        ref.invalidate(childProfilesProvider),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      data: (profiles) => _ProfilePickerContent(
                        profiles: profiles,
                        activeId: activeId,
                        isSaving: selectionState.isLoading,
                        onSelect: (profile) =>
                            _selectProfile(context, ref, profile),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _selectProfile(
    BuildContext context,
    WidgetRef ref,
    ChildProfile profile,
  ) async {
    try {
      await ref
          .read(activeChildProfileIdStateProvider.notifier)
          .setActiveChildProfileId(profile.id);
      if (!context.mounted) {
        return;
      }
      continueJourney(ref, context);
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save that reader.')),
      );
    }
  }
}

class _ProfilePickerContent extends StatelessWidget {
  const _ProfilePickerContent({
    required this.profiles,
    required this.activeId,
    required this.isSaving,
    required this.onSelect,
  });

  final List<ChildProfile> profiles;
  final String? activeId;
  final bool isSaving;
  final ValueChanged<ChildProfile> onSelect;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - StoriaSpacing.xxl;
        final compact = width < 540;
        final single = width < 274 || scale > 1.3;
        final gap = compact ? StoriaSpacing.md : StoriaSpacing.xl;
        final cardWidth = single
            ? width.clamp(0, 320).toDouble()
            : compact
            ? (width - gap) / 2
            : 242.0;
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StoriaSpacing.lg,
                vertical: StoriaSpacing.xxl,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Center(
                    child: CustomPaint(
                      painter: const _Underline(),
                      child: Text(
                        'Who’s reading?',
                        textAlign: TextAlign.center,
                        style: aquaText(
                          size: compact ? 32 : 54,
                          weight: FontWeight.bold,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: StoriaSpacing.xl),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: compact ? 255 : 500),
                    child: Text(
                      'Choose your name so we can save your place.',
                      textAlign: TextAlign.center,
                      style: aquaText(
                        size: compact ? 16 : 17,
                        color: _C.inkMuted,
                        height: 1.45,
                      ),
                    ),
                  ),
                  const SizedBox(height: StoriaSpacing.xxl),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    child: Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final (i, profile) in profiles.indexed)
                          SizedBox(
                            width: cardWidth,
                            child: _ProfileChoiceCard(
                              key: ValueKey(profile.id),
                              index: i,
                              compact: compact,
                              profile: profile,
                              selected: activeId == profile.id,
                              onTap: isSaving ? null : () => onSelect(profile),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: StoriaSpacing.xxl),
                  SizedBox(
                    width: 230,
                    child: AquaButton(
                      label: 'Add another child',
                      icon: CupertinoIcons.add,
                      secondary: true,
                      onPressed: isSaving
                          ? null
                          : () => pushAddProfile(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PickerHeader extends StatelessWidget {
  const _PickerHeader();
  @override
  Widget build(BuildContext context) => AquaPaper(
    child: SafeArea(
      bottom: false,
      child: Container(
        height: 62,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _C.line)),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              left: StoriaSpacing.md,
              child: Navigator.canPop(context)
                  ? IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(
                        CupertinoIcons.chevron_left,
                        color: _C.ink,
                      ),
                    )
                  : const AquaLights(diameter: 12),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CoralHead(size: 30),
                const SizedBox(width: StoriaSpacing.sm),
                Text(
                  'Loratone',
                  textScaler: TextScaler.noScaling,
                  style: aquaText(size: 23, weight: FontWeight.bold),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _Underline extends CustomPainter {
  const _Underline();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height + 6;
    canvas.drawPath(
      Path()
        ..moveTo(.48 * w, h + 3)
        ..quadraticBezierTo(.72 * w, h - 4, .98 * w, h)
        ..lineTo(.73 * w, h + 3),
      Paint()
        ..color = _C.sun
        ..strokeWidth = 5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Underline old) => false;
}

class _ProfileChoiceCard extends StatelessWidget {
  const _ProfileChoiceCard({
    super.key,
    required this.profile,
    required this.index,
    required this.selected,
    required this.compact,
    required this.onTap,
  });
  final ChildProfile profile;
  final int index;
  final bool selected, compact;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final subtitle = [
      'Ages ${profile.ageBand.replaceAll('-', '–')}',
      if (profile.readingLevel?.isNotEmpty ?? false) profile.readingLevel,
    ].join(' • ');
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(compact ? 14 : 18),
      side: BorderSide(
        color: selected ? _C.deepMint : _C.edge,
        width: selected ? 2 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: 'Choose ${profile.displayName}',
      child: DecoratedBox(
        decoration: ShapeDecoration(shape: shape, shadows: _C.shadow),
        child: Material(
          color: _C.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: compact ? 1 : 1.30,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _ReaderPortrait(index),
                      if (profile.isDefault)
                        Positioned(
                          bottom: StoriaSpacing.sm,
                          left: StoriaSpacing.sm,
                          child: Container(
                            decoration: const ShapeDecoration(
                              shape: StadiumBorder(),
                              color: _C.surface,
                              shadows: _C.shadow,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: StoriaSpacing.sm,
                              vertical: StoriaSpacing.xs,
                            ),
                            child: Text(
                              'Default',
                              style: aquaText(
                                size: 11,
                                weight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(
                    compact ? StoriaSpacing.md : StoriaSpacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              profile.displayName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: aquaText(
                                size: compact ? 21 : 24,
                                weight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            width: compact ? 26 : 34,
                            height: compact ? 26 : 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: selected ? null : _C.gloss,
                              color: selected ? _C.deepMint : null,
                              boxShadow: _C.shadow,
                            ),
                            child: Icon(
                              selected
                                  ? CupertinoIcons.check_mark
                                  : CupertinoIcons.chevron_right,
                              size: compact ? 16 : 19,
                              color: _C.surface,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: StoriaSpacing.xs),
                      Text(
                        subtitle,
                        style: aquaText(
                          size: compact ? 13 : 14,
                          color: _C.inkMuted,
                        ),
                      ),
                    ],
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

class _ReaderPortrait extends StatelessWidget {
  const _ReaderPortrait(this.index);
  final int index;
  // Crop the bundled illustrations in proportion to the card, including the
  // transparent margins around the cloud drawing.
  static const art = [
    ('cloud.png', _C.butter, 2.78, -.56, -.025),
    ('unicorn.webp', _C.foam, 1.62, -.08, -.29),
    ('runner.png', _C.lilac, 1.25, -.06, 0.0),
    ('heart.webp', _C.blush, 1.53, -.27, -.16),
  ];
  @override
  Widget build(BuildContext context) {
    final (asset, color, scale, x, y) = art[index % art.length];
    return ColoredBox(
      color: color,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          return Stack(
            children: [
              Positioned(
                left: w * x,
                top: w * y,
                width: w * scale,
                child: Image.asset(
                  'assets/images/intro/$asset',
                  excludeFromSemantics: true,
                  color: color,
                  colorBlendMode: BlendMode.darken,
                ),
              ),
              Positioned(
                top: StoriaSpacing.lg,
                left: index.isEven ? StoriaSpacing.sm : null,
                right: index.isOdd ? StoriaSpacing.sm : null,
                child: Icon(
                  CupertinoIcons.sparkles,
                  size: 26,
                  color: index.isEven ? _C.coral : _C.deepMint,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
