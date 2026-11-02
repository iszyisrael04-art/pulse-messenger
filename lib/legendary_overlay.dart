import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'avatar.dart';
import 'gift_visuals.dart';
import 'legendary_catalog.dart';
import 'repository.dart' hide Row;

/// Plays the existing legendary gift clip through Pulse's regular video player.
/// The packed file already contains the visible clip in its left half; the
/// viewport crops away the matte half without changing or re-encoding the file.
class PulseLegendaryOverlay extends StatefulWidget {
  const PulseLegendaryOverlay({
    super.key,
    required this.repo,
    required this.event,
    required this.onComplete,
    this.sound = true,
  });
  final PulseRepository repo;
  final Map event;
  final VoidCallback onComplete;
  final bool sound;

  @override
  State<PulseLegendaryOverlay> createState() => _PulseLegendaryOverlayState();
}

class _PulseLegendaryOverlayState extends State<PulseLegendaryOverlay>
    with WidgetsBindingObserver {
  Player? _player;
  VideoController? _video;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _deadline;
  bool _started = false, _ready = false, _failed = false, _done = false;
  bool _closed = false;

  String get _sku => widget.event['sku'].toString();
  PulseLegendaryGift get _gift => pulseCinematicGifts[_sku]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deadline = Timer(const Duration(seconds: 12), _fail);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      if (MediaQuery.disableAnimationsOf(context)) {
        _failed = true;
        _deadline?.cancel();
        _deadline = Timer(const Duration(seconds: 3), _complete);
      } else {
        unawaited(_start());
      }
    }
    _syncPlayback();
  }

  Future<void> _start() async {
    try {
      final player = Player(
        configuration: const PlayerConfiguration(title: 'Pulse legendary gift'),
      );
      _player = player;
      _video = VideoController(player);
      _subscriptions.add(
        player.stream.completed.listen((completed) {
          if (completed) _complete();
        }),
      );
      _subscriptions.add(player.stream.error.listen((_) => _fail()));

      await player.setVolume(widget.sound ? 35 : 0);
      if (_closed) return;
      await player
          .open(
            Media('asset:///assets/gifts/${_sku}_packed.mp4'),
            play: false,
          )
          .timeout(const Duration(seconds: 8));
      if (_closed) return;

      _deadline?.cancel();
      _deadline = Timer(
        Duration(milliseconds: _gift.durationMs + 8000),
        _complete,
      );
      setState(() => _ready = true);
      _syncPlayback();
    } catch (_) {
      _fail();
    }
  }

  void _syncPlayback() {
    if (_closed || _done) return;
    final life = WidgetsBinding.instance.lifecycleState;
    final active =
        _ready &&
        !_failed &&
        TickerMode.of(context) &&
        (life == null || life == AppLifecycleState.resumed);
    if (active) {
      unawaited(_player?.play().catchError((_) {}));
    } else {
      unawaited(_player?.pause().catchError((_) {}));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _syncPlayback();

  @override
  void didUpdateWidget(covariant PulseLegendaryOverlay old) {
    super.didUpdateWidget(old);
    if (old.sound != widget.sound)
      unawaited(_player?.setVolume(widget.sound ? 35 : 0).catchError((_) {}));
  }

  void _fail() {
    if (_done || _closed || _failed) return;
    _failed = true;
    _ready = false;
    _deadline?.cancel();
    final player = _player;
    _player = null;
    _video = null;
    unawaited(player?.dispose());
    if (mounted) setState(() {});
    _deadline = Timer(const Duration(seconds: 3), _complete);
  }

  void _complete() {
    if (_done || _closed) return;
    _done = true;
    _deadline?.cancel();
    unawaited(_player?.stop().catchError((_) {}));
    widget.onComplete();
  }

  @override
  void dispose() {
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    _deadline?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        if (_ready && _video != null)
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final width = bounds.maxWidth;
                if (!width.isFinite || width <= 0)
                  return const SizedBox.shrink();
                final height = width / _gift.aspectRatio;
                return Center(
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: width * 2,
                        maxWidth: width * 2,
                        minHeight: height,
                        maxHeight: height,
                        child: SizedBox(
                          width: width * 2,
                          height: height,
                          child: Video(
                            controller: _video!,
                            controls: NoVideoControls,
                            fit: BoxFit.fill,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        if (_failed)
          Positioned.fill(
            child: Center(
              child: AspectRatio(
                aspectRatio: _gift.aspectRatio,
                child: Image.asset(
                  'assets/gifts/thumb_${_sku}.png',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        PulseGiftNotice(
          name: widget.event['display_name']?.toString() ?? 'Viewer',
          title: _gift.title,
          quantity:
              ((widget.event['combo_quantity'] ?? widget.event['quantity'])
                          as num? ??
                      1)
                  .toInt(),
          coins: (widget.event['coins'] as num?)?.toInt() ?? _gift.coins,
          alignment: const Alignment(-1, -.66),
          test: widget.event['is_test'] == true,
          avatar: PulseAvatar(
            repo: widget.repo,
            path: widget.event['avatar_path'],
            userId: widget.event['sender_id'],
            name: widget.event['display_name'],
            radius: 19,
          ),
          gift: PulseGiftModel(sku: _sku),
        ),
      ],
    ),
  );
}
