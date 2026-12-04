import 'dart:math' as math;
import 'dart:ui';

/// World is [worldWidth] columns wide and infinitely deep.
/// Row 0 is the surface walkway; rows >= 1 are underground.
const int worldWidth = 48;
const int spawnX = worldWidth ~/ 2;

/// Rows per ore "layer". Deeper layers have better ore.
const int layerHeight = 80;

// Cell encoding: low 4 bits = base block, higher bits = flags on empty cells.
const int baseMask = 0xF;
const int flagLadder = 0x10;
const int flagPillar = 0x20;

const int cellAir = 0;
const int cellDirt = 1;
const int cellStone = 2;
const int cellOreStart = 3; // 3..8 => Ore.values[cell - 3]

enum Ore {
  topaz('Topaz', 5, Color(0xFFFFB300)),
  sapphire('Sapphire', 12, Color(0xFF2979FF)),
  amethyst('Amethyst', 30, Color(0xFFAB47BC)),
  emerald('Emerald', 75, Color(0xFF00C853)),
  ruby('Ruby', 180, Color(0xFFE53935)),
  gold('Gold', 450, Color(0xFFFFD740));

  const Ore(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;
}

enum Dir {
  left(-1, 0),
  right(1, 0),
  up(0, -1),
  down(0, 1);

  const Dir(this.dx, this.dy);
  final int dx;
  final int dy;
}

// ---------------------------------------------------------------------------
// Tuning
// ---------------------------------------------------------------------------

const double moveInterval = 0.12; // seconds per walking step
const double fallInterval = 0.07; // seconds per cell while falling
const double stoneWarnTime = 1.2; // seconds a loose stone wobbles before falling
const double energyPerBlock = 1.5;
const double energyPerStep = 0.25;

/// Seconds-per-block base hardness at a given depth (divided by drill power).
double hardness(int depth, int cell) {
  final base = 0.35 + depth * 0.012;
  final b = cell & baseMask;
  if (b == cellDirt) return base;
  if (b == cellStone) return base * 4;
  return base * (1.5 + (b - cellOreStart) * 0.5);
}

// ---------------------------------------------------------------------------
// Upgrades
// ---------------------------------------------------------------------------

enum UpgradeKind { drill, battery, backpack, ladders, pillars, destroyers, shocks }

class UpgradeDef {
  const UpgradeDef({
    required this.kind,
    required this.name,
    required this.blurb,
    required this.baseCost,
    required this.growth,
    required this.maxLevel,
    required this.valueAt,
    required this.unit,
  });

  final UpgradeKind kind;
  final String name;
  final String blurb;
  final int baseCost;
  final double growth;
  final int maxLevel;
  final double Function(int level) valueAt;
  final String unit;

  /// Cost to go from [level] to [level] + 1.
  int costFor(int level) => (baseCost * math.pow(growth, level - 1)).round();

  String format(int level) {
    final v = valueAt(level);
    final text = v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
    return '$text$unit';
  }
}

final Map<UpgradeKind, UpgradeDef> upgradeDefs = {
  for (final d in [
    UpgradeDef(
      kind: UpgradeKind.drill,
      name: 'Drill',
      blurb: 'Dig through blocks faster.',
      baseCost: 50,
      growth: 1.55,
      maxLevel: 40,
      valueAt: (l) => 1 + 0.6 * (l - 1),
      unit: 'x speed',
    ),
    UpgradeDef(
      kind: UpgradeKind.battery,
      name: 'Battery',
      blurb: 'Stay underground longer.',
      baseCost: 40,
      growth: 1.5,
      maxLevel: 40,
      valueAt: (l) => 120 + 70.0 * (l - 1),
      unit: ' energy',
    ),
    UpgradeDef(
      kind: UpgradeKind.backpack,
      name: 'Backpack',
      blurb: 'Carry more ore per trip.',
      baseCost: 60,
      growth: 1.5,
      maxLevel: 40,
      valueAt: (l) => 12 + 8.0 * (l - 1),
      unit: ' ore',
    ),
    UpgradeDef(
      kind: UpgradeKind.ladders,
      name: 'Ladders',
      blurb: 'Climb back out of deep shafts.',
      baseCost: 40,
      growth: 1.45,
      maxLevel: 40,
      valueAt: (l) => 12 + 8.0 * (l - 1),
      unit: ' ladders',
    ),
    UpgradeDef(
      kind: UpgradeKind.pillars,
      name: 'Pillars',
      blurb: 'Brace tunnels so stones cannot fall in.',
      baseCost: 40,
      growth: 1.45,
      maxLevel: 40,
      valueAt: (l) => 6 + 4.0 * (l - 1),
      unit: ' pillars',
    ),
    UpgradeDef(
      kind: UpgradeKind.destroyers,
      name: 'Stone Destroyers',
      blurb: 'Required to mine stone. One is used up per stone.',
      baseCost: 30,
      growth: 1.45,
      maxLevel: 40,
      valueAt: (l) => 3.0 * (l - 1),
      unit: ' destroyers',
    ),
    UpgradeDef(
      kind: UpgradeKind.shocks,
      name: 'Shock Absorbers',
      blurb: 'Survive longer falls.',
      baseCost: 80,
      growth: 1.8,
      maxLevel: 20,
      valueAt: (l) => 3 + 1.0 * (l - 1),
      unit: ' cells',
    ),
  ])
    d.kind: d,
};

/// Depth the current run must reach before a reboot (prestige) is offered.


/// Total permanent ore bonus for a best reboot depth of [deepest]: +25% at the
/// 100 m minimum and +1% per extra metre (150 m = +75%, 175 m = +100%).
/// It is a high-water mark, not cumulative: only beating your best depth
/// raises it.
double rebootBonusFor(int deepest) => math.max(0, deepest - 75) / 100;

/// Shallowest depth a first reboot is offered at.
const int minRebootDepth = 100;
