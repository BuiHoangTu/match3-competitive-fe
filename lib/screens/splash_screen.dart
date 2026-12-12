import 'package:flutter/material.dart';

/// Full-screen startup splash displaying `assets/images/splash_art.jpg` with
/// a Campfire & Timber loading bar positioned over the bottom foliage band.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.minimumDuration = const Duration(seconds: 3),
    this.initializationFuture,
    this.onFinished,
  });

  /// Minimum time the splash screen remains visible before [onFinished] fires.
  final Duration minimumDuration;

  /// Optional async startup work (e.g. session restore) awaited alongside
  /// [minimumDuration].
  final Future<void>? initializationFuture;

  /// Called once both [minimumDuration] and [initializationFuture] complete.
  final VoidCallback? onFinished;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.minimumDuration,
    )..forward();

    _awaitStartup();
  }

  Future<void> _awaitStartup() async {
    await Future.wait<void>([
      Future<void>.delayed(widget.minimumDuration),
      if (widget.initializationFuture != null) widget.initializationFuture!,
    ]);
    if (!mounted || _finished) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF161C19),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/splash_art.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (_, __, ___) => const ColoredBox(
              color: Color(0xFF161C19),
            ),
          ),
          // Subtle bottom gradient scrim so the loading bar reads cleanly over
          // the foreground bushes across all aspect ratios.
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 180,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00161C19),
                    Color(0xCC0E1310),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) {
                      final progress = _controller.value.clamp(0.0, 1.0);
                      final pct = (progress * 100).round();
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Entering the Wild...',
                                style: TextStyle(
                                  color: Color(0xFFF4EFE6),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              Text(
                                '$pct%',
                                style: const TextStyle(
                                  color: Color(0xFFE5A93B),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 12,
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E1310),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFF2E3B33),
                                width: 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(
                                widthFactor: progress,
                                child: Container(
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Color(0xFFE85D2A),
                                        Color(0xFFE5A93B),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
