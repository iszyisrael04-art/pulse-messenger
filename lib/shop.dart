import 'gift_assets.dart';
import 'pulse_coin.dart';
import 'gift_cinematic.dart';
import 'admin_rewards.dart';
import 'gift_visuals.dart';
import 'package:flutter/material.dart';
import 'repository.dart' hide Row;
import 'social_repository.dart';
import 'creator_access.dart';
import 'regional_pricing.dart';
import 'payment_test.dart';
import 'purchase.dart';
import 'withdrawals.dart';

class PulseShopPage extends StatefulWidget {
  const PulseShopPage({super.key, required this.repo});
  final PulseRepository repo;
  @override
  State<PulseShopPage> createState() => _PulseShopPageState();
}

class _PulseShopPageState extends State<PulseShopPage> {
  Future<void> previewGift(Map gift) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        var revision = 0;
        var sound = true;
        var finished = false;
        return StatefulBuilder(
          builder: (context, update) => Dialog.fullscreen(
            backgroundColor: Colors.black,
            child: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: PulseLiveGiftPresentation(
                      key: ValueKey(revision),
                      repo: widget.repo,
                      event: {
                        ...gift,
                        'quantity': 1,
                        'display_name': 'Preview',
                        'preview_only': true,
                        'avatar_path': null,
                        'sender_id': null,
                      },
                      sound: sound,
                      onComplete: () {
                        if (context.mounted) update(() => finished = true);
                      },
                    ),
                  ),
                  Positioned(
                    top: 8, left: 12, right: 12,
                    child: Row(
                      children: [
                        Expanded(child: Text('Free gift preview', style: const TextStyle(color: Colors.white, fontSize: 18))),
                        IconButton(
                          tooltip: sound ? 'Mute preview' : 'Enable preview sound',
                          onPressed: () => update(() => sound = !sound),
                          icon: Icon(sound ? Icons.volume_up : Icons.volume_off, color: Colors.white),
                        ),
                        IconButton(
                          tooltip: 'Close preview',
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                  if (finished)
                    Center(
                      child: FilledButton.icon(
                        onPressed: () => update(() { revision++; finished = false; }),
                        icon: const Icon(Icons.replay),
                        label: const Text('Replay'),
                      ),
                    ),
                  const Positioned(
                    bottom: 18, left: 16, right: 16,
                    child: Text('No gift is sent. No coins are spent.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Map<String, dynamic>? wallet;
  int testCoins = 0;
  String? error;
  bool busy = false, paymentsEnabled = false;
  late final store = SocialStore(widget.repo);
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await widget.repo.rpc('wallet', {});
      final testWallet = await widget.repo.rpc('test_wallet', {});
      testCoins = (testWallet['coins'] as num).toInt();
      try {
        final status = await widget.repo.db.functions.invoke(
          'pulse-payments',
          body: {'action': 'health'},
        );
        paymentsEnabled =
            status.data is Map && status.data['purchases_enabled'] == true;
      } catch (_) {
        paymentsEnabled = false;
      }
      if (mounted)
        setState(() => wallet = Map<String, dynamic>.from(data as Map));
    } catch (e) {
      if (mounted) setState(() => error = socialError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(44),
        child: TextButton.icon(
          onPressed: () =>
              redeemPulseReward(context, widget.repo).then((_) => load()),
          icon: const Icon(Icons.redeem),
          label: const Text('Redeem code'),
        ),
      ),
      title: const Text('Pulse shop'),
      actions: [
        IconButton(
          onPressed: busy ? null : load,
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: PulseRegionalPrices(
      repo: widget.repo,
      builder: (context, prices, currencyPicker) => RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Your wallet',
            style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          ),
          if (testCoins > 0)
            Card(
              child: ListTile(
                leading: const Icon(Icons.science_outlined),
                title: Text('$testCoins test coins'),
                subtitle: const Text(
                  'Use Test gifts in LIVE. No cash value, P-coins, battle score or public rank credit.',
                ),
              ),
            ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${wallet?['coins'] ?? '—'} Coins',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text(
                    'Use normal coins to send gifts. Normal coins cannot be withdrawn.',
                  ),
                  const Divider(height: 32),
                  Text(
                    '${wallet?['p_coins'] ?? '—'} P-coins',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Text(
                    'Earn P-coins from gifts. Current gift prices and rewards are listed below. A Rose costs 10 normal coins and earns 0.5 P-coins.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              PulseWithdrawalsPage(repo: widget.repo),
                        ),
                      );
                      await load();
                    },
                    child: const Text('Withdraw P-coins'),
                  ),
                  const Text(
                    'Open Withdraw P-coins to see available earnings and bank payout status. Withdrawals are disabled until live payment setup is complete.',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Buy coins',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          currencyPicker,
          for (final pack in wallet?['coin_packs'] as List? ?? [])
            ListTile(
              leading: const PulseCoin(),
              title: Text('${pack['coins']} coins'),
              subtitle: Text(prices.label(pack['usd_cents'] as int)),
              trailing: TextButton(
                onPressed: !paymentsEnabled
                    ? null
                    : () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PulsePurchasePage(
                              repo: widget.repo,
                              sku: pack['sku'] as String,
                              title: '${pack['coins']} coins',
                              usdCents: pack['usd_cents'] as int,
                            ),
                          ),
                        );
                        await load();
                      },
                child: Text(paymentsEnabled ? 'Buy' : 'Live setup pending'),
              ),
            ),
          const Text(
            'Live coin checkout is not enabled yet. Pulse is currently in Kora sandbox mode, so test payments will never add coins. Coin purchases unlock after Kora live checkout is activated and live credentials are enabled.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PulseCreatorAccessPage(store: store),
              ),
            ),
            icon: const Icon(Icons.trending_up),
            label: const Text('Boost views & animated profile'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PulsePaymentTestPage(repo: widget.repo),
              ),
            ),
            icon: const Icon(Icons.science_outlined),
            label: const Text('Test checkout · no real money'),
          ),
          const SizedBox(height: 24),
          const Text(
            'Gift collection',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          TextButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (c) => AlertDialog(
              title: const Text('Footage credits'),
              content: SingleChildScrollView(child: SelectableText(pulseGiftCredits.values.join('\n\n'))),
              actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
            )),
            icon: const Icon(Icons.info_outline), label: const Text('Footage credits'),
          ),
          for (final gift in wallet?['gifts'] as List? ?? [])
            ListTile(
              leading: SizedBox(
                width: 52,
                height: 52,
                child: PulseGiftModel(sku: gift['sku']),
              ),
              title: Text('${gift['title']}'),
              trailing: TextButton(
                onPressed: () => previewGift(gift as Map),
                child: const Text('Preview'),
              ),
              subtitle: Text(
                '${gift['coins']} coins → ${gift['p_coins']} P-coins for the recipient\n${pulseGiftHasVideo(gift as Map) ? 'Wildlife video' : 'Notification only'}',
              ),
            ),
          if (error != null) Text(error!),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
    ),
  );
}
