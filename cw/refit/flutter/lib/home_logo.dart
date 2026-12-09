import 'package:flutter/material.dart';

class RifitHomeLogo extends StatelessWidget {
  const RifitHomeLogo({super.key, required this.onPressed, this.textStyle});

  final VoidCallback onPressed;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'RIFIT 첫 화면',
    excludeFromSemantics: true,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 44),
        foregroundColor:
            textStyle?.color ?? DefaultTextStyle.of(context).style.color,
      ),
      child: Text(
        'RIFIT',
        semanticsLabel: 'RIFIT 첫 화면',
        style: textStyle ?? DefaultTextStyle.of(context).style,
      ),
    ),
  );
}
