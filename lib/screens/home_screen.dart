// T-v0.6-A04 — Home / lobby screen (mode select)
// T-v0.7-01 — Keyboard focus + tab order
//
// Shows the wildlife plaza as the lobby, with buildings as the main navigation.
//
// Tab order starts at account settings and continues through the plaza buildings.
//
// Route: /home  (see router.dart)

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models/user_profile.dart';
import '../services/account_client.dart';
import '../theme/wild_theme.dart';
import '../widgets/matchmaking_waiting_panel.dart';

/// Home / lobby screen.
///
/// Accepts [profile] for display and three stub callbacks for the game modes.
/// Each callback is expected to navigate to the game view screen; the actual
/// navigation is wired by sub-tracks A08 + B.
///
/// On first mount, optionally calls [onAutoResumeCheck] to detect an active
/// server-side match (set by the router; calls /matchmaking/status). When
/// the user has reloaded the page mid-match, the returned mode triggers the
/// corresponding mode handler so the player is taken straight back into the
/// match instead of seeing the lobby briefly. Solo matches resume via
/// localStorage in the game view itself; the shell does not auto-launch
/// solo because there's no server signal.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.profile,
    required this.onPracticePressed,
    required this.onVsBotPressed,
    required this.onVsHumanPressed,
    required this.onAccountPressed,
    this.onVsHumanQueueCancel,
    this.onAutoResumeCheck,
    this.onAutoResumeModeLaunch,
    this.loadUserState,
  });

  /// Currently signed-in user, used to display avatar + name.
  final UserProfile profile;

  /// Starts a practice (solo) match. Returns when launch completes.
  final Future<void> Function() onPracticePressed;

  /// Starts a vs-Bot (PvE) match. Returns when launch completes.
  final Future<void> Function() onVsBotPressed;

  /// Starts PvP matchmaking. Returns when launch completes.
  final Future<void> Function() onVsHumanPressed;

  /// Cancels an in-flight PvP matchmaking request.
  final VoidCallback? onVsHumanQueueCancel;

  /// Navigates to the account screen.
  final VoidCallback onAccountPressed;

  /// Optional one-shot check for an active server-side match. Returns the
  /// mode ("pve" or "turn_based") to auto-resume, or null if none.
  /// Failures (network down, etc.) should resolve to null — auto-resume
  /// is opportunistic, never blocking.
  final Future<String?> Function()? onAutoResumeCheck;

  /// Optional direct launch path used only for server-side auto-resume.
  ///
  /// Normal button presses intentionally route through character selection.
  /// Auto-resume is different: the room already exists, so picking a new
  /// character would be misleading and could not affect the active match.
  final Future<void> Function(String mode)? onAutoResumeModeLaunch;

  /// Optional account state loader for level, XP, and wallet display.
  final Future<AccountUserState> Function()? loadUserState;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _pvpQueueBubbleSize = 72;
  static const double _pvpQueueBubbleMargin = 16;

  /// True while a launch is in flight. Subsequent taps are ignored —
  /// matchmaking is idempotent per home-screen session.
  bool _launching = false;
  bool _pvpQueueVisible = false;
  bool _pvpQueueExpanded = true;
  int _pvpQueueElapsedSeconds = 0;
  int _pvpLaunchGeneration = 0;
  Timer? _pvpQueueTimer;
  Offset? _pvpQueueBubbleOffset;
  Future<AccountUserState>? _userStateFuture;

  @override
  void initState() {
    super.initState();
    _userStateFuture = widget.loadUserState?.call();
    final check = widget.onAutoResumeCheck;
    if (check != null) {
      // Run after the first frame so any UI from build() is at least scheduled
      // before we potentially navigate away.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final mode = await check();
        if (!mounted) return;
        switch (mode) {
          case 'pve':
            await _runLaunch(
              () => (widget.onAutoResumeModeLaunch ??
                  (_) => widget.onVsBotPressed())(
                'pve',
              ),
              dialogLabel: 'Resuming match…',
            );
            break;
          case 'turn_based':
            await _runLaunch(
              () => (widget.onAutoResumeModeLaunch ??
                  (_) => widget.onVsHumanPressed())('turn_based'),
              dialogLabel: 'Resuming match…',
            );
            break;
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loadUserState != widget.loadUserState) {
      _userStateFuture = widget.loadUserState?.call();
    }
  }

  @override
  void dispose() {
    _pvpQueueTimer?.cancel();
    super.dispose();
  }

  /// Gate a launch behind [_launching] so duplicate taps no-op, and show a
  /// modal "searching" dialog while the future is in flight when
  /// [dialogLabel] is non-null. Solo skips the dialog (launch is instant).
  Future<void> _runLaunch(
    Future<void> Function() launch, {
    String? dialogLabel,
  }) async {
    if (_launching) return;
    setState(() => _launching = true);

    bool dialogOpen = false;
    if (dialogLabel != null && mounted) {
      dialogOpen = true;
      // ignore: unawaited_futures
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: AlertDialog(
            key: const Key('matchmaking_dialog'),
            content: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 16),
                Flexible(child: Text(dialogLabel)),
              ],
            ),
          ),
        ),
      );
    }

    try {
      await launch();
    } finally {
      if (dialogOpen && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (mounted) {
        setState(() => _launching = false);
      }
    }
  }

  Future<void> _runPvpLaunch() async {
    if (_launching) return;
    final generation = ++_pvpLaunchGeneration;
    _startPvpQueueTimer();
    setState(() {
      _launching = true;
      _pvpQueueVisible = true;
      _pvpQueueExpanded = true;
      _pvpQueueElapsedSeconds = 0;
      _pvpQueueBubbleOffset = null;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || generation != _pvpLaunchGeneration) return;

    try {
      await widget.onVsHumanPressed();
    } finally {
      if (mounted && generation == _pvpLaunchGeneration) {
        setState(() {
          _launching = false;
          _pvpQueueVisible = false;
        });
        _stopPvpQueueTimer();
      }
    }
  }

  Future<void> _showTrainingOptions() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Training Ground'),
        content: const Text('Choose how you would like to play.'),
        actions: [
          TextButton(
            key: const Key('practice_button'),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _runLaunch(widget.onPracticePressed);
            },
            child: const Text('Practice'),
          ),
          TextButton(
            key: const Key('vs_bot_button'),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _runLaunch(
                widget.onVsBotPressed,
                dialogLabel: 'Finding bot opponent…',
              );
            },
            child: const Text('vs Bot'),
          ),
          FilledButton(
            key: const Key('vs_human_button'),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _runPvpLaunch();
            },
            child: const Text('vs Human'),
          ),
        ],
      ),
    );
  }

  Future<void> _showComingSoon(String building) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Coming soon'),
        content: Text('$building is still being prepared. Check back soon!'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _cancelPvpLaunch() {
    if (!_pvpQueueVisible) return;
    _pvpLaunchGeneration++;
    widget.onVsHumanQueueCancel?.call();
    setState(() {
      _launching = false;
      _pvpQueueVisible = false;
    });
    _stopPvpQueueTimer();
  }

  void _startPvpQueueTimer() {
    _pvpQueueTimer?.cancel();
    _pvpQueueTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _pvpQueueElapsedSeconds++);
    });
  }

  void _stopPvpQueueTimer() {
    _pvpQueueTimer?.cancel();
    _pvpQueueTimer = null;
  }

  void _shrinkPvpQueuePanel() {
    if (!_pvpQueueVisible || !_pvpQueueExpanded) return;
    setState(() {
      _pvpQueueExpanded = false;
      _pvpQueueBubbleOffset ??= _defaultPvpQueueBubbleOffset(context);
    });
  }

  void _expandPvpQueuePanel() {
    if (!_pvpQueueVisible || _pvpQueueExpanded) return;
    setState(() => _pvpQueueExpanded = true);
  }

  void _dragPvpQueueBubble(DragUpdateDetails details) {
    setState(() {
      final current =
          _pvpQueueBubbleOffset ?? _defaultPvpQueueBubbleOffset(context);
      _pvpQueueBubbleOffset =
          _clampPvpQueueBubbleOffset(context, current + details.delta);
    });
  }

  Offset _defaultPvpQueueBubbleOffset(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    return _clampPvpQueueBubbleOffset(
      context,
      Offset(
        size.width -
            padding.right -
            _pvpQueueBubbleMargin -
            _pvpQueueBubbleSize,
        size.height -
            padding.bottom -
            _pvpQueueBubbleMargin -
            _pvpQueueBubbleSize,
      ),
    );
  }

  Offset _clampPvpQueueBubbleOffset(BuildContext context, Offset offset) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final minX = padding.left + _pvpQueueBubbleMargin;
    final rawMaxX = size.width -
        padding.right -
        _pvpQueueBubbleMargin -
        _pvpQueueBubbleSize;
    final minY = padding.top + _pvpQueueBubbleMargin;
    final rawMaxY = size.height -
        padding.bottom -
        _pvpQueueBubbleMargin -
        _pvpQueueBubbleSize;
    final maxX = rawMaxX < minX ? minX : rawMaxX;
    final maxY = rawMaxY < minY ? minY : rawMaxY;
    return Offset(
      offset.dx.clamp(minX, maxX).toDouble(),
      offset.dy.clamp(minY, maxY).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Account actions and town buildings share one focus traversal group.
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Stack(
        children: [
          Scaffold(
            body: LayoutBuilder(
              builder: (context, constraints) {
                final sceneHeight = constraints.maxHeight;
                final sceneWidth = math.max(
                  constraints.maxWidth,
                  sceneHeight * (1671 / 941),
                );
                final scaleX = sceneWidth / 1671;
                final scaleY = sceneHeight / 941;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: sceneWidth,
                    height: sceneHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.asset(
                          'assets/images/home/background.png',
                          fit: BoxFit.fill,
                          semanticLabel: 'Wildlife town plaza at sunset',
                        ),
                        _TownBuilding(
                          key: const Key('town_training_ground'),
                          label: 'Training Ground',
                          asset: 'training_ground.png',
                          left: 105,
                          top: 45,
                          width: 475,
                          height: 335,
                          scaleX: scaleX,
                          scaleY: scaleY,
                          onTap: _showTrainingOptions,
                        ),
                        _TownBuilding(
                          key: const Key('town_pet_shop'),
                          label: 'Pet Shop',
                          asset: 'pet_shop.png',
                          left: 515,
                          top: 45,
                          width: 355,
                          height: 285,
                          scaleX: scaleX,
                          scaleY: scaleY,
                          onTap: () => _showComingSoon('Pet Shop'),
                        ),
                        _TownBuilding(
                          key: const Key('town_wildcorp'),
                          label: 'Wildcorp',
                          asset: 'wildcorp.png',
                          left: 875,
                          top: 35,
                          width: 420,
                          height: 335,
                          scaleX: scaleX,
                          scaleY: scaleY,
                          onTap: () => _showComingSoon('Wildcorp'),
                        ),
                        _TownBuilding(
                          key: const Key('town_mission_hall'),
                          label: 'Mission Hall',
                          asset: 'mission_hall.png',
                          left: 20,
                          top: 300,
                          width: 520,
                          height: 340,
                          scaleX: scaleX,
                          scaleY: scaleY,
                          onTap: () => _showComingSoon('Mission Hall'),
                        ),
                        _TownBuilding(
                          key: const Key('town_food_store'),
                          label: 'Food Store',
                          asset: 'food_store.png',
                          left: 780,
                          top: 290,
                          width: 365,
                          height: 260,
                          scaleX: scaleX,
                          scaleY: scaleY,
                          onTap: () => _showComingSoon('Food Store'),
                        ),
                        _TownBuilding(
                          key: const Key('town_decoration'),
                          label: 'Decoration',
                          asset: 'decoration.png',
                          left: 1190,
                          top: 300,
                          width: 465,
                          height: 350,
                          scaleX: scaleX,
                          scaleY: scaleY,
                          onTap: () => _showComingSoon('Decoration'),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 16,
            right: 12,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Wild Match',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.foreground,
                      fontWeight: FontWeight.w800,
                      shadows: const [
                        Shadow(color: Colors.black87, blurRadius: 8),
                      ],
                    ),
                  ),
                ),
                _PlayerHud(
                  profile: widget.profile,
                  userStateFuture: _userStateFuture,
                ),
                const SizedBox(width: 4),
                Semantics(
                  label: 'Account settings',
                  button: true,
                  child: IconButton(
                    key: const Key('account_button'),
                    tooltip: 'Account',
                    onPressed: widget.onAccountPressed,
                    icon: const Icon(Icons.account_circle_outlined),
                    color: AppColors.foreground,
                    style: IconButton.styleFrom(
                      backgroundColor:
                          AppColors.supportBackground.withValues(alpha: 0.72),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_pvpQueueVisible && _pvpQueueExpanded)
            Positioned.fill(
              child: GestureDetector(
                key: const Key('pvp_queue_outside_tap_area'),
                behavior: HitTestBehavior.translucent,
                onTap: _shrinkPvpQueuePanel,
              ),
            ),
          if (_pvpQueueVisible && _pvpQueueExpanded)
            Positioned(
              right: 12,
              bottom: 18,
              child: SafeArea(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: MatchmakingWaitingPanel(
                    modeLabel: 'vs Human',
                    elapsedSeconds: _pvpQueueElapsedSeconds,
                    onShrink: _shrinkPvpQueuePanel,
                    onCancel: _cancelPvpLaunch,
                  ),
                ),
              ),
            ),
          if (_pvpQueueVisible && !_pvpQueueExpanded)
            Positioned(
              left: (_pvpQueueBubbleOffset ??
                      _defaultPvpQueueBubbleOffset(context))
                  .dx,
              top: (_pvpQueueBubbleOffset ??
                      _defaultPvpQueueBubbleOffset(context))
                  .dy,
              child: GestureDetector(
                key: const Key('pvp_queue_bubble_drag_area'),
                onPanUpdate: _dragPvpQueueBubble,
                child: MatchmakingWaitingPanel(
                  modeLabel: 'vs Human',
                  compact: true,
                  elapsedSeconds: _pvpQueueElapsedSeconds,
                  onExpand: _expandPvpQueuePanel,
                  onCancel: _cancelPvpLaunch,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TownBuilding extends StatelessWidget {
  const _TownBuilding({
    super.key,
    required this.label,
    required this.asset,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.scaleX,
    required this.scaleY,
    required this.onTap,
  });

  final String label;
  final String asset;
  final double left;
  final double top;
  final double width;
  final double height;
  final double scaleX;
  final double scaleY;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left * scaleX,
      top: top * scaleY,
      width: width * scaleX,
      height: height * scaleY,
      child: Semantics(
        label: label,
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20 * scaleX),
            child: Image.asset(
              'assets/images/home/$asset',
              fit: BoxFit.contain,
              semanticLabel: label,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerHud extends StatelessWidget {
  const _PlayerHud({required this.profile, required this.userStateFuture});

  final UserProfile profile;
  final Future<AccountUserState>? userStateFuture;

  @override
  Widget build(BuildContext context) {
    final shadow = const [Shadow(color: Colors.black87, blurRadius: 6)];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 19,
          backgroundImage: profile.avatarUrl == null
              ? null
              : NetworkImage(profile.avatarUrl!),
          backgroundColor: AppColors.supportBackground,
          child: profile.avatarUrl == null
              ? Text(
                  profile.displayName.isEmpty
                      ? '?'
                      : profile.displayName[0].toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.foreground,
                    fontWeight: FontWeight.w700,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                  ),
                )
              : null,
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                profile.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.foreground,
                  fontWeight: FontWeight.w700,
                  shadows: shadow,
                ),
              ),
              FutureBuilder<AccountUserState>(
                future: userStateFuture,
                builder: (context, snapshot) {
                  final details = snapshot.hasData
                      ? 'Lv ${snapshot.data!.level} · ${snapshot.data!.coins} coins'
                      : 'Ready to play';
                  return Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.foreground,
                      fontSize: 11,
                      shadows: shadow,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
