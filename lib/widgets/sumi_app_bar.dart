import 'package:flutter/material.dart';

import '../theme/sumi_colors.dart';

/// Transparent app bar with a centered bold title, matching the settings mock.
AppBar sumiAppBar(
  BuildContext context,
  String title, {
  List<Widget>? actions,
}) {
  return AppBar(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: true,
    leading: IconButton(
      tooltip: 'Назад',
      onPressed: () => Navigator.of(context).maybePop(),
      icon: const Icon(
        Icons.arrow_back_rounded,
        color: SumiColors.textPrimary,
        size: 26,
      ),
    ),
    title: Text(
      title,
      style: const TextStyle(
        color: SumiColors.textPrimary,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
    ),
    actions: actions,
  );
}
