import 'legendary_overlay.dart';
import 'legendary_catalog.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import 'avatar.dart';
import 'gift_visuals.dart';
import 'repository.dart' hide Row;

/// All non-cinematic gifts use their still artwork and a plain LIVE notice.
class _PulseClassicGiftPresentation extends StatefulWidget {
  const _PulseClassicGiftPresentation({
    super.key,
    required this.repo,
    required this.event,
    required this.onComplete,
    this.fast = false,
  });
  final PulseRepository repo;
  final Map event;
  final VoidCallback onComplete;
  final bool fast;

  @override
  State<_PulseClassicGiftPresentation> createState() =>
      __PulseClassicGiftPresentationState();
}

class __PulseClassicGiftPresentationState
    extends State<_PulseClassicGiftPresentation> {
  Timer? deadline;
  bool started = false, finished = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      deadline = Timer(
        Duration(milliseconds: widget.fast ? 1500 : 3000),
        complete,
      );
    }
  }

  @override
  void didUpdateWidget(covariant _PulseClassicGiftPresentation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event['combo_quantity'] !=
        widget.event['combo_quantity']) {
      deadline?.cancel();
      deadline = Timer(const Duration(seconds: 3), complete);
    }
  }

  void complete() {
    if (!mounted || finished) return;
    finished = true;
    deadline?.cancel();
    widget.onComplete();
  }

  @override
  void dispose() {
    deadline?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sku = widget.event['sku']?.toString() ?? '';
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          PulseGiftNotice(
            name: widget.event['display_name']?.toString() ?? 'Viewer',
            title: widget.event['title']?.toString() ?? sku,
            quantity:
                ((widget.event['combo_quantity'] ?? widget.event['quantity'])
                            as num? ??
                        1)
                    .toInt(),
            test: widget.event['is_test'] == true,
            giftSku: sku,
            coins: pulseCinematicGifts[sku]?.coins,
            avatar: PulseAvatar(
              repo: widget.repo,
              path: widget.event['avatar_path'],
              userId: widget.event['sender_id'],
              name: widget.event['display_name'],
              radius: 19,
            ),
            gift: PulseGiftModel(sku: sku),
          ),
        ],
      ),
    );
  }
}

/// The thirteen configured Legendary and Premium gifts play their video.
/// All other gifts stay image-only and retain the existing notification flow.
class PulseLiveGiftPresentation extends StatelessWidget {
  const PulseLiveGiftPresentation({
    super.key,
    required this.repo,
    required this.event,
    required this.onComplete,
    this.sound = true,
    this.fast = false,
  });
  final PulseRepository repo;
  final Map event;
  final VoidCallback onComplete;
  final bool sound, fast;

  @override
  Widget build(BuildContext context) => pulseLegendaryForEvent(event) != null
      ? PulseLegendaryOverlay(
          repo: repo,
          event: event,
          onComplete: onComplete,
          sound: sound,
        )
      : _PulseClassicGiftPresentation(
          repo: repo,
          event: event,
          onComplete: onComplete,
          fast: fast,
        );
}
