import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_messenger/gift_assets.dart';

void main() {
  const videoSkus = <String>[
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

  test('only the nine Legendary and four Premium gifts use video', () {
    expect(videoSkus, hasLength(13));
    for (final sku in videoSkus) {
      expect(
        pulseGiftHasVideo({'sku': sku, 'coins': 60000}),
        isTrue,
        reason: '$sku must use its bundled gift video',
      );
    }
    for (final sku in [
      'rose',
      'heart',
      'coffee',
      'star',
      'fire',
      'crown',
      'diamond',
      'rocket',
      'pearl',
      'butterfly',
      'fireworks',
      'trophy',
      'saturn',
      'castle',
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
}
