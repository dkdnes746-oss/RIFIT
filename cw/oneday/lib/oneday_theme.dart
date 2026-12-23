import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'jobs.dart';

const onedayPrimary = Color(0xff4959cd);
const onedayAccent = Color(0xffb4c3ff);
const onedayText = Color(0xfff1f3ff);
const onedayMuted = Color(0xffaab6d0);
const onedayLine = Color(0xff384360);
const onedayCanvas = Color(0xff0b0f20);
const onedaySurface = Color(0xff151b31);
const onedaySelection = Color(0xff28345e);
const onedayWhite = Color(0xffffffff);

const onedayBackdrop = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xff1c2141), onedayCanvas, Color(0xff141b33)],
  stops: [0, .57, 1],
);

const walletMuted = Color(0xffdbe1ff);
const walletAccent = Color(0xffd4e3ff);
const walletSheen = Color(0x59a6afff);
const walletPayStyle = TextStyle(
  color: walletAccent,
  fontSize: 19,
  height: 1.2,
  fontWeight: FontWeight.w800,
  fontFeatures: [ui.FontFeature.tabularFigures()],
);

IconData jobIcon(JobCategory category) => switch (category) {
  JobCategory.cafe => Icons.coffee_outlined,
  JobCategory.restaurant => Icons.restaurant_outlined,
  JobCategory.retail => Icons.shopping_bag_outlined,
  JobCategory.event => Icons.confirmation_number_outlined,
};

class WalletPlate extends StatelessWidget {
  const WalletPlate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(15));
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x583c4ec6),
            blurRadius: 17,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: [Color(0xff171c3d), Color(0xff29285e), Color(0xff45377f)],
              stops: [0, .51, 1],
            ),
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(.63, -1.2),
                radius: .86,
                colors: [Color(0x508695ff), Color(0x008695ff)],
              ),
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: walletSheen),
              ),
              child: Material(type: MaterialType.transparency, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = const BorderRadius.all(Radius.circular(16)),
    this.raised = false,
  });

  final Widget child;
  final BorderRadius radius;
  final bool raised;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: raised
            ? const [
                BoxShadow(
                  color: Color(0x70060914),
                  blurRadius: 22,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 17, sigmaY: 17),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xed1c2441), Color(0xf011172c)],
              ),
              border: Border.all(color: const Color(0xff303955)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
