import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'jobs.dart';

const onedayGreen = Color(0xff12634d);
const onedayDark = Color(0xff152d28);
const onedayMuted = Color(0xff4e645b);
const onedayLine = Color(0xffdbe5de);
const onedayCanvas = Color(0xfff6f8f5);
const onedayMint = Color(0xffe3f1e8);
const onedayWhite = Color(0xffffffff);

IconData jobIcon(JobCategory category) => switch (category) {
  JobCategory.cafe => Icons.coffee_outlined,
  JobCategory.restaurant => Icons.restaurant_outlined,
  JobCategory.retail => Icons.shopping_bag_outlined,
  JobCategory.event => Icons.confirmation_number_outlined,
};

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
                  color: Color(0x30336556),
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
                colors: [Color(0xe1ffffff), Color(0xaee8f8f1)],
              ),
              border: Border.all(color: const Color(0xe6ffffff)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
