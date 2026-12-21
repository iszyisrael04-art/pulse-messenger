import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/gift_assets.dart';
import '../lib/gift_visuals.dart';
import '../lib/gifter_ranks.dart';

void main() {
  test('Only the nine Legendary and four Premium gifts can play video', () {
    const videoSkus = [
      'legend_lion_king',
      'legend_phoenix',
      'legend_thunder_god',
      'legend_phantom_supercar',
      'legend_cosmic_rocket',
      'legend_royal_palace',
      'legend_galaxy_dragon',
      'legend_pulse_legend',
      'legend_pulse_universe',
      'premium_royal_stallion',
      'premium_white_tiger',
      'premium_fire_dragon',
      'premium_great_shark',
    ];
    expect(videoSkus, hasLength(13));
    for (final sku in videoSkus) {
      expect(pulseGiftHasVideo({'sku': sku, 'coins': 60000}), isTrue);
    }

    for (final sku in [
      'rose',
      'heart',
      'crown',
      'wizard_filter',
      'galaxy',
      'untrusted',
      'lion',
      'royal_lions',
      'gorilla',
      'thunder_falcon',
    ]) {
      expect(
        pulseGiftHasVideo({'sku': sku, 'coins': 60000}),
        isFalse,
        reason: '$sku must remain a still gift',
      );
    }
    expect(
      pulseGiftHasVideo({
        'sku': 'premium_great_shark',
        'coins': 45000,
        'notification_only': true,
      }),
      isFalse,
    );
  });

  testWidgets(
    'Small-screen notification includes sender, gift image and count without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PulseGiftNotice(
              name: 'A very long sender name',
              title: 'Rose',
              quantity: 7,
              avatar: CircleAvatar(child: Text('A')),
              gift: PulseGiftModel(sku: 'rose'),
            ),
          ),
        ),
      );
      expect(find.text('Sent Rose'), findsOneWidget);
      expect(find.text('×7'), findsOneWidget);
      expect(find.byType(PulseGiftModel), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Ten earned rank badges remain available', (tester) async {
    for (var rank = 1; rank <= 10; rank++) {
      await tester.pumpWidget(
        MaterialApp(
          home: PulseRankBadge(rank: rank, size: 100, label: true),
        ),
      );
      expect(find.text(pulseGifterNames[rank]), findsOneWidget);
    }
  });
}
