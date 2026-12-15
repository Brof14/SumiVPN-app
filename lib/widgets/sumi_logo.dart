import 'package:flutter/material.dart';

class SumiLogo extends StatelessWidget {
  const SumiLogo({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Sumi',
      image: true,
      child: Image.asset(
        'assets/sumi-logo.webp',
        width: compact ? 138 : 166,
        height: compact ? 43 : 51,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
      ),
    );
  }
}
