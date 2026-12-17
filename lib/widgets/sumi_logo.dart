import 'package:flutter/material.dart';

class SumiLogo extends StatelessWidget {
  const SumiLogo({
    super.key,
    this.compact = false,
    this.showVpn = false,
    this.width,
  });

  final bool compact;
  final bool showVpn;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final logoWidth = width ?? (compact ? 138.0 : 166.0);
    final logoHeight = logoWidth * 154 / 500;
    final image = Image.asset(
      'assets/sumi-logo.webp',
      width: logoWidth,
      height: logoHeight,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
    );
    return Semantics(
      label: showVpn ? 'Sumi VPN' : 'Sumi',
      image: true,
      child: !showVpn
          ? image
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                image,
                Transform.translate(
                  offset: Offset(logoWidth * 0.17, -logoHeight * 0.06),
                  child: Text(
                    'VPN',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: logoWidth * 0.19,
                      height: 0.82,
                      fontWeight: FontWeight.w900,
                      letterSpacing: logoWidth * 0.004,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
