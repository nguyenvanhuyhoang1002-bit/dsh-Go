import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../state/app_info.dart';
import '../theme/motion.dart';

/// Motion cues for NOVA's original rabbit artwork. The illustration itself is
/// never recoloured, redrawn, cropped, or replaced; only its position and scale
/// receive small, state-specific transforms.
enum NovaMascotMood { idle, greeting, listening, thinking, working, speaking, success, error }

class NovaMascotMotion extends StatefulWidget {
  const NovaMascotMotion({
    super.key,
    required this.height,
    this.width,
    this.mood = NovaMascotMood.idle,
    this.flip = false,
    this.paused = false,
    this.onShown,
    this.excludeFromSemantics = false,
  }) : assert(height > 0),
       assert(width == null || width > 0);

  /// Height of the full image viewport.
  final double height;

  /// Optional viewport width. The original artwork's 80:69 aspect is used otherwise.
  final double? width;

  final NovaMascotMood mood;

  /// Mirrors the artwork while the mascot walks to the left.
  final bool flip;

  /// Pauses both the GIF and the state motion without removing the mascot.
  final bool paused;

  /// Called once when the original image has produced its first frame.
  final VoidCallback? onShown;

  final bool excludeFromSemantics;

  static const asset = 'assets/nova/nova_mascot.gif';
  static const artworkAspect = 80 / 69;

  @override
  NovaMascotMotionState createState() => NovaMascotMotionState();
}

class NovaMascotMotionState extends State<NovaMascotMotion> with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  bool _appVisible = true;
  bool _reduced = false;
  bool _tickersEnabled = true;
  bool _shownNotified = false;

  /// Visible to widget tests so playback gating can be verified.
  @visibleForTesting
  bool get isMoving => _motion.isAnimating;

  /// Visible to widget tests so a real animation tick can be verified.
  @visibleForTesting
  double get motionValue => _motion.value;

  bool get _canAnimate => !_reduced && _tickersEnabled && _appVisible && !widget.paused;

  @override
  void initState() {
    super.initState();
    _appVisible = _visibleIn(WidgetsBinding.instance.lifecycleState);
    WidgetsBinding.instance.addObserver(this);
  }

  static bool _visibleIn(AppLifecycleState? state) => switch (state) {
    null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = AppMotion.reduced(context);
    _tickersEnabled = TickerMode.valuesOf(context).enabled;
    _syncMotion();
  }

  @override
  void didUpdateWidget(NovaMascotMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) _syncMotion();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final wasVisible = _appVisible;
    _appVisible = _visibleIn(state);
    if (wasVisible == _appVisible) return;
    _syncMotion();
    if (mounted) setState(() {});
  }

  void _syncMotion() {
    if (_canAnimate) {
      if (!_motion.isAnimating) _motion.repeat();
    } else if (_motion.isAnimating) {
      _motion.stop(canceled: false);
    }
  }

  void _notifyShown() {
    if (_shownNotified || widget.onShown == null) return;
    _shownNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onShown?.call();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  ({double dx, double dy, double angle, double scale}) _pose(double phase) {
    final wave = math.sin(phase * math.pi * 2);
    final bounce = math.sin(phase * math.pi * 2).abs();
    switch (widget.mood) {
      case NovaMascotMood.idle:
        return (dx: 0, dy: -1.25 * wave, angle: 0.012 * wave, scale: 1 + 0.004 * wave);
      case NovaMascotMood.greeting:
        final hop = math.sin(phase * math.pi * 4).abs();
        return (dx: 0, dy: -2.4 * hop, angle: 0.012 * math.sin(phase * math.pi * 4), scale: 1 + 0.008 * hop);
      case NovaMascotMood.listening:
        return (dx: 0, dy: -0.6 * wave, angle: 0.008 * wave, scale: 1 + 0.012 * (0.5 + 0.5 * wave));
      case NovaMascotMood.thinking:
        return (dx: 0.75 * math.sin(phase * math.pi * 2), dy: -0.8 * wave, angle: 0.022 * wave, scale: 1);
      case NovaMascotMood.working:
        final busy = math.sin(phase * math.pi * 4).abs();
        return (dx: 0, dy: -1.8 * busy, angle: 0.008 * math.sin(phase * math.pi * 4), scale: 1 + 0.004 * busy);
      case NovaMascotMood.speaking:
        return (dx: 0, dy: -0.5 * wave, angle: 0, scale: 1 + 0.016 * (0.5 + 0.5 * wave));
      case NovaMascotMood.success:
        return (dx: 0, dy: -2.7 * bounce, angle: 0.01 * wave, scale: 1 + 0.007 * bounce);
      case NovaMascotMood.error:
        final shake = math.sin(phase * math.pi * 6);
        return (dx: 0.45 * shake, dy: 0, angle: 0.014 * shake, scale: 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final moving = _canAnimate;
    final width = widget.width ?? widget.height * NovaMascotMotion.artworkAspect;
    final image = RepaintBoundary(
      child: TickerMode(
        enabled: moving,
        child: Image.asset(
          NovaMascotMotion.asset,
          width: width,
          height: widget.height,
          fit: BoxFit.contain,
          alignment: Alignment.bottomCenter,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          gaplessPlayback: true,
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
            if (frame != null || wasSynchronouslyLoaded) _notifyShown();
            return child;
          },
          errorBuilder: (context, error, stackTrace) {
            _notifyShown();
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final animated = SizedBox(
      width: width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _motion,
        child: image,
        builder: (context, child) {
          final pose = _pose(moving ? _motion.value : 0);
          return Transform.translate(
            offset: Offset(pose.dx, pose.dy),
            child: Transform.rotate(
              angle: pose.angle,
              alignment: Alignment.bottomCenter,
              child: Transform.scale(
                scale: pose.scale,
                alignment: Alignment.bottomCenter,
                child: Transform.flip(
                  flipX: widget.flip,
                  child: child,
                ),
              ),
            ),
          );
        },
      ),
    );

    if (widget.excludeFromSemantics) return animated;
    return Semantics(image: true, label: AppInfo.wordmark, child: ExcludeSemantics(child: animated));
  }
}
