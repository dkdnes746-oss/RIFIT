import 'package:catdog/psig_palette.dart';
import 'package:flutter/material.dart';

class AdviceTheme extends StatelessWidget {
  const AdviceTheme({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: psigWhite, child: child);
}
