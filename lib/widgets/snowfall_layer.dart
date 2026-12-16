import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/sumi_colors.dart';

/// A transparent Scaffold placed over the winter background and falling snow.
///
/// Screens use `backgroundColor: Colors.transparent` so the snow stays visible
/// behind all content. Snow runs on a single ticker at about 30 fps and pauses
/// when the app is not in the foreground.
class WinterScaffold extends StatelessWidget {
  const WinterScaffold({
    super.key,
    required this.snowEnabled,
    required this.body,
    this.appBar,
    this.resizeToAvoidBottomInset = true,
  });

  final bool snowEnabled;
  final Widget body;
  final PreferredSizeWidget? appBar;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: SumiColors.background),
        const Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(painter: _WinterBackdropPainter()),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(child: Snowfall(enabled: snowEnabled)),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          resizeToAvoidBottomInset: resizeToAvoidBottomInset,
          body: body,
        ),
      ],
    );
  }
}

/// Lightweight, real-time falling snow.
///
/// The animation repaints only one [CustomPaint] layer through a [Ticker].
/// It never rebuilds widgets, caps the repaint rate at ~30 fps, and stops the
/// ticker while the app is in the background or animations are disabled.
class Snowfall extends StatefulWidget {
  const Snowfall({super.key, this.enabled = true});

  final bool enabled;

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _SnowfallState extends State<Snowfall>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _SnowClock _clock;
  late final List<_Flake> _flakes;
  bool _animationsDisabled = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _clock = _SnowClock()..attach(this);
    _flakes = _buildFlakes();
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disabled = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disabled != _animationsDisabled) {
      _animationsDisabled = disabled;
      _syncTicker();
    }
  }

  @override
  void didUpdateWidget(covariant Snowfall oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground != _foreground) {
      _foreground = foreground;
      _syncTicker();
    }
  }

  void _syncTicker() {
    final shouldRun = widget.enabled && !_animationsDisabled && _foreground;
    if (shouldRun) {
      _clock.start();
    } else {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SnowPainter(clock: _clock, flakes: _flakes),
        isComplex: true,
        willChange: !_animationsDisabled,
      ),
    );
  }
}

class _SnowClock extends ChangeNotifier {
  static const double _frameIntervalSeconds = 1 / 30;

  Ticker? _ticker;
  double _offset = 0;
  double _rawLast = 0;
  double _lastNotified = 0;
  double _seconds = 0;

  double get seconds => _seconds;

  void attach(TickerProvider vsync) {
    _ticker = vsync.createTicker(_onTick);
  }

  void start() {
    final ticker = _ticker;
    if (ticker == null || ticker.isActive) return;
    _rawLast = 0;
    _lastNotified = 0;
    ticker.start();
  }

  void stop() {
    final ticker = _ticker;
    if (ticker == null || !ticker.isActive) return;
    _offset += _rawLast;
    _rawLast = 0;
    ticker.stop();
  }

  void _onTick(Duration elapsed) {
    final raw = elapsed.inMicroseconds / 1000000;
    _rawLast = raw;
    final seconds = _offset + raw;
    if (seconds - _lastNotified < _frameIntervalSeconds) return;
    _lastNotified = seconds;
    _seconds = seconds;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }
}

class _Flake {
  const _Flake({
    required this.startX,
    required this.startY,
    required this.phase,
    required this.sway,
    required this.swaySpeed,
    required this.fallSpeed,
    required this.radius,
    required this.color,
    required this.kind,
  });

  final double startX;
  final double startY;
  final double phase;
  final double sway;
  final double swaySpeed;
  final double fallSpeed;
  final double radius;
  final Color color;

  /// 0 = soft dot, 1 = small six-ray flake, 2 = detailed crystal.
  final int kind;
}

final List<double> _cosAxes = [
  math.cos(0),
  math.cos(math.pi / 3),
  math.cos(2 * math.pi / 3),
];
final List<double> _sinAxes = [
  math.sin(0),
  math.sin(math.pi / 3),
  math.sin(2 * math.pi / 3),
];

List<_Flake> _buildFlakes() {
  final random = math.Random(20261216);
  final flakes = <_Flake>[];

  void add(int kind, double radiusMin, double radiusMax, double alphaMin,
      double alphaMax, double speedMin, double speedMax) {
    final depth = (speedMin + speedMax) / 2;
    flakes.add(
      _Flake(
        startX: random.nextDouble(),
        startY: random.nextDouble(),
        phase: random.nextDouble() * math.pi * 2,
        sway: 0.008 + random.nextDouble() * 0.022 * depth,
        swaySpeed: 0.35 + random.nextDouble() * 0.75,
        fallSpeed: (speedMin + random.nextDouble() * (speedMax - speedMin)) * 0.055,
        radius: radiusMin + random.nextDouble() * (radiusMax - radiusMin),
        color: Color.fromRGBO(
          241,
          238,
          255,
          alphaMin + random.nextDouble() * (alphaMax - alphaMin),
        ),
        kind: kind,
      ),
    );
  }

  for (var i = 0; i < 24; i++) {
    add(0, 1.0, 2.4, 0.22, 0.55, 0.75, 1.45);
  }
  for (var i = 0; i < 10; i++) {
    add(1, 3.2, 5.6, 0.28, 0.58, 0.55, 1.15);
  }
  for (var i = 0; i < 5; i++) {
    add(2, 6.2, 10.5, 0.34, 0.62, 0.38, 0.78);
  }
  return flakes;
}

class _SnowPainter extends CustomPainter {
  _SnowPainter({required this.clock, required this.flakes})
      : super(repaint: clock);

  final _SnowClock clock;
  final List<_Flake> flakes;

  final Paint _fill = Paint()..isAntiAlias = true;
  final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final width = size.width;
    final height = size.height;
    final t = clock.seconds;
    final scale = (width / 390).clamp(0.72, 1.7).toDouble();
    final verticalPadding = 28.0 * scale;
    final span = height + verticalPadding * 2;

    for (final flake in flakes) {
      final y = ((flake.startY * span + t * flake.fallSpeed * height) % span) -
          verticalPadding;
      final swayOffset =
          math.sin(t * flake.swaySpeed + flake.phase) * flake.sway * width;
      final x = ((flake.startX * width + swayOffset) % width + width) % width;
      final radius = flake.radius * scale;
      final center = Offset(x, y);

      switch (flake.kind) {
        case 0:
          _fill.color = flake.color;
          canvas.drawCircle(center, radius, _fill);
          break;
        case 1:
          _stroke
            ..color = flake.color
            ..strokeWidth = math.max(1.0, radius * 0.24);
          for (var axis = 0; axis < 3; axis++) {
            final dx = _cosAxes[axis] * radius;
            final dy = _sinAxes[axis] * radius;
            canvas.drawLine(
              Offset(center.dx - dx, center.dy - dy),
              Offset(center.dx + dx, center.dy + dy),
              _stroke,
            );
          }
          break;
        default:
          _stroke
            ..color = flake.color
            ..strokeWidth = math.max(1.05, radius * 0.15);
          for (var axis = 0; axis < 3; axis++) {
            final dx = _cosAxes[axis] * radius;
            final dy = _sinAxes[axis] * radius;
            final endA = Offset(center.dx + dx, center.dy + dy);
            final endB = Offset(center.dx - dx, center.dy - dy);
            canvas.drawLine(endB, endA, _stroke);
            final branchStartA = Offset(
              center.dx + dx * 0.58,
              center.dy + dy * 0.58,
            );
            canvas.drawLine(
              branchStartA,
              Offset(
                branchStartA.dx - dy * 0.30 + dx * 0.16,
                branchStartA.dy + dx * 0.30 + dy * 0.16,
              ),
              _stroke,
            );
            canvas.drawLine(
              branchStartA,
              Offset(
                branchStartA.dx + dy * 0.30 + dx * 0.16,
                branchStartA.dy - dx * 0.30 + dy * 0.16,
              ),
              _stroke,
            );
            canvas.drawCircle(endB, radius * 0.09, _fill..color = flake.color);
          }
          break;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => false;
}

class _WinterBackdropPainter extends CustomPainter {
  const _WinterBackdropPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 576;
    final shurikenCenters = [
      Offset(size.width * 0.21, size.height * 0.34),
      Offset(size.width * 0.91, size.height * 0.50),
      Offset(size.width * 0.07, size.height * 0.57),
      Offset(size.width * 0.78, size.height * 0.68),
      Offset(size.width * 0.22, size.height * 0.79),
    ];
    for (var i = 0; i < shurikenCenters.length; i++) {
      _drawShuriken(
        canvas,
        shurikenCenters[i],
        size.width * (i == 1 ? 0.09 : 0.075),
        i.isEven ? 0.56 : -0.38,
      );
    }

    final snowflakes = [
      Offset(size.width * 0.11, size.height * 0.31),
      Offset(size.width * 0.67, size.height * 0.30),
      Offset(size.width * 0.94, size.height * 0.41),
      Offset(size.width * 0.12, size.height * 0.65),
      Offset(size.width * 0.86, size.height * 0.74),
      Offset(size.width * 0.53, size.height * 0.76),
      Offset(size.width * 0.36, size.height * 0.44),
    ];
    for (var index = 0; index < snowflakes.length; index++) {
      _drawSnowflake(
        canvas,
        snowflakes[index],
        (index.isEven ? 7 : 4.5) * scale,
        Colors.white.withValues(alpha: index.isEven ? 0.22 : 0.13),
      );
    }

    final dots = [
      Offset(size.width * 0.09, size.height * 0.40),
      Offset(size.width * 0.84, size.height * 0.31),
      Offset(size.width * 0.50, size.height * 0.25),
      Offset(size.width * 0.21, size.height * 0.72),
      Offset(size.width * 0.91, size.height * 0.60),
    ];
    for (final point in dots) {
      canvas.drawCircle(
        point,
        1.5 * scale,
        Paint()..color = Colors.white.withValues(alpha: 0.24),
      );
    }

    _drawSnowDrift(canvas, size, scale);
  }

  void _drawShuriken(Canvas canvas, Offset center, double radius, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -radius)
      ..lineTo(radius * 0.32, -radius * 0.28)
      ..lineTo(radius, -radius * 0.12)
      ..lineTo(radius * 0.34, radius * 0.30)
      ..lineTo(0, radius)
      ..lineTo(-radius * 0.34, radius * 0.30)
      ..lineTo(-radius, radius * 0.12)
      ..lineTo(-radius * 0.32, -radius * 0.28)
      ..close();
    canvas.drawPath(
      path,
      Paint()..color = const Color(0xFF242033).withValues(alpha: 0.52),
    );
    canvas.drawCircle(
      Offset.zero,
      radius * 0.16,
      Paint()..color = SumiColors.background,
    );
    canvas.restore();
  }

  void _drawSnowflake(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.45 * (radius / 7)
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 3; index++) {
      final angle = math.pi * index / 3;
      final delta = Offset(math.cos(angle), math.sin(angle)) * radius;
      canvas.drawLine(center - delta, center + delta, paint);
      final endA = center + delta;
      final branchA = delta * -0.22;
      final normal = Offset(-delta.dy, delta.dx) * 0.18;
      canvas.drawLine(endA, endA + branchA + normal, paint);
      canvas.drawLine(endA, endA + branchA - normal, paint);
      final endB = center - delta;
      canvas.drawLine(endB, endB - branchA + normal, paint);
      canvas.drawLine(endB, endB - branchA - normal, paint);
    }
  }

  void _drawSnowDrift(Canvas canvas, Size size, double scale) {
    final top = size.height - 36 * scale;
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, top + 8 * scale)
      ..cubicTo(
        size.width * 0.12,
        top - 8 * scale,
        size.width * 0.20,
        top + 15 * scale,
        size.width * 0.34,
        top + 4 * scale,
      )
      ..cubicTo(
        size.width * 0.50,
        top - 7 * scale,
        size.width * 0.65,
        top + 13 * scale,
        size.width * 0.77,
        top + 1 * scale,
      )
      ..cubicTo(
        size.width * 0.88,
        top - 7 * scale,
        size.width * 0.93,
        top + 8 * scale,
        size.width,
        top - 1 * scale,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFCAC5F4),
            Color(0xFFF3F0FF),
            Color(0xFFB3A7E5),
          ],
        ).createShader(
          Rect.fromLTWH(0, top - 10 * scale, size.width, 46 * scale),
        ),
    );
    final highlight = Path()
      ..moveTo(0, top + 8 * scale)
      ..cubicTo(
        size.width * 0.12,
        top - 8 * scale,
        size.width * 0.20,
        top + 15 * scale,
        size.width * 0.34,
        top + 4 * scale,
      )
      ..cubicTo(
        size.width * 0.50,
        top - 7 * scale,
        size.width * 0.65,
        top + 13 * scale,
        size.width * 0.77,
        top + 1 * scale,
      )
      ..cubicTo(
        size.width * 0.88,
        top - 7 * scale,
        size.width * 0.93,
        top + 8 * scale,
        size.width,
        top - 1 * scale,
      );
    canvas.drawPath(
      highlight,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.78)
        ..strokeWidth = 2 * scale
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _WinterBackdropPainter oldDelegate) => false;
}
