import 'package:flutter/material.dart';

import '../game/config.dart';
import '../game/miner_sim.dart';
import 'theme.dart';

const _icons = <UpgradeKind, IconData>{
  UpgradeKind.drill: Icons.hardware,
  UpgradeKind.battery: Icons.battery_charging_full,
  UpgradeKind.backpack: Icons.backpack,
  UpgradeKind.ladders: Icons.stairs,
  UpgradeKind.pillars: Icons.vertical_align_center,
  UpgradeKind.destroyers: Icons.broken_image,
  UpgradeKind.shocks: Icons.shield,
};

String money(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return '\$$b';
}

class ShopPanel extends StatelessWidget {
  const ShopPanel({super.key, required this.sim, required this.onClose});
  final MinerSim sim;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onClose,
      child: Container(
        color: Colors.black54,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        child: GestureDetector(
          onTap: () {}, // swallow taps inside the card
          child: Container(
            constraints: const BoxConstraints(maxWidth: 560),
            decoration: panelDecoration(color: kPanelSolid, radius: 20),
            child: ListenableBuilder(
              listenable: sim,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Header(sim: sim, onClose: onClose),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                      children: [
                        _SellCard(sim: sim),
                        const SizedBox(height: 10),
                        for (final k in UpgradeKind.values) ...[
                          _UpgradeTile(sim: sim, kind: k),
                          const SizedBox(height: 8),
                        ],
                        _RebootCard(sim: sim),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.sim, required this.onClose});
  final MinerSim sim;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 8, 8),
      child: Row(
        children: [
          const Icon(Icons.storefront, color: kAmber),
          const SizedBox(width: 10),
          Text('Shop', style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          Text(money(sim.money),
              style: const TextStyle(color: kAmber, fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(width: 6),
          IconButton(onPressed: onClose, icon: const Icon(Icons.close)),
        ],
      ),
    );
  }
}

class _SellCard extends StatelessWidget {
  const _SellCard({required this.sim});
  final MinerSim sim;

  @override
  Widget build(BuildContext context) {
    final hasOre = sim.inventoryCount > 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: panelDecoration(color: kPanelLight, radius: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Ore', style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Text('${sim.inventoryCount}/${sim.backpackCap}',
                  style: const TextStyle(color: Colors.white70)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final o in Ore.values)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.diamond, color: o.color, size: 18),
                  const SizedBox(width: 4),
                  Text('${sim.data.inventory[o.index]}',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: sim.data.inventory[o.index] > 0 ? Colors.white : Colors.white38)),
                  const SizedBox(width: 4),
                  Text('${o.label} \$${(o.value * sim.oreMultiplier).round()}',
                      style: const TextStyle(fontSize: 11, color: Colors.white54)),
                ]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton(
                onPressed: hasOre ? sim.sellAll : null,
                child: Text(hasOre ? 'Sell all  ${money(sim.inventoryValue)}' : 'Nothing to sell'),
              ),
              const Spacer(),
              const Text('Auto-sell', style: TextStyle(fontSize: 12)),
              Switch(value: sim.data.autoSell, onChanged: sim.setAutoSell),
            ],
          ),
        ],
      ),
    );
  }
}

class _UpgradeTile extends StatelessWidget {
  const _UpgradeTile({required this.sim, required this.kind});
  final MinerSim sim;
  final UpgradeKind kind;

  @override
  Widget build(BuildContext context) {
    final def = upgradeDefs[kind]!;
    final lvl = sim.level(kind);
    final maxed = sim.isMaxed(kind);
    final afford = sim.canAfford(kind);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: panelDecoration(color: kPanelLight, radius: 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: kAmber.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_icons[kind], color: kAmber),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${def.name}  ·  Lv $lvl',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(def.blurb, style: const TextStyle(fontSize: 12, color: Colors.white60)),
                const SizedBox(height: 2),
                Text(
                  maxed
                      ? '${def.format(lvl)}  (max)'
                      : '${def.format(lvl)}  →  ${def.format(lvl + 1)}',
                  style: const TextStyle(fontSize: 12, color: Colors.lightGreenAccent),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: afford ? () => sim.buy(kind) : null,
            child: Text(maxed ? 'MAX' : money(sim.upgradeCost(kind))),
          ),
        ],
      ),
    );
  }
}

class _RebootCard extends StatelessWidget {
  const _RebootCard({required this.sim});
  final MinerSim sim;

  @override
  Widget build(BuildContext context) {
    final next = 1 + rebootBonusFor(sim.canReboot ? sim.deepest : sim.rebootDepth);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.cyanAccent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.restart_alt, color: Colors.cyanAccent),
            const SizedBox(width: 8),
            Text('Reboot  (level ${sim.prestige})',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ]),
          const SizedBox(height: 4),
          Text(
            'Reset money, upgrades and the mine for a permanent ore bonus: '
            'ore sells for ${(sim.oreMultiplier * 100).round()}% → ${(next * 100).round()}%. '
            'The bonus is set by your best depth (+1% per metre past 75 m), so dig deeper before rebooting for more.',
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
          const SizedBox(height: 8),
          sim.canReboot
              ? FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.cyanAccent),
                  onPressed: () => _confirm(context),
                  child: const Text('Reboot now'),
                )
              : Text(
                  'Reach ${sim.rebootDepth} m this run to unlock (deepest: ${sim.deepest} m).',
                  style: const TextStyle(fontSize: 12, color: Colors.white54),
                ),
        ],
      ),
    );
  }

  Future<void> _confirm(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reboot?'),
        content: const Text('Your money, upgrades and mine will be reset. This keeps only your ore bonus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Reboot')),
        ],
      ),
    );
    if (ok == true) sim.reboot();
  }
}
