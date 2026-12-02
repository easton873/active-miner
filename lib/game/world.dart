import 'dart:math' as math;

import 'config.dart';

/// Procedurally generated, infinitely deep world.
///
/// Generation is deterministic per [seed]; only player-made changes are stored
/// in [mods], which keeps save files small.
class World {
  World(this.seed, {Map<int, int>? mods}) : mods = mods ?? <int, int>{};

  final int seed;
  final Map<int, int> mods;
  final Map<int, int> _generated = <int, int>{};

  static int keyOf(int x, int y) => y * worldWidth + x;

  bool inBounds(int x, int y) => x >= 0 && x < worldWidth && y >= 0;

  /// Cell at [x],[y]. Out-of-bounds columns are solid (bedrock-like) stone.
  int get(int x, int y) {
    if (x < 0 || x >= worldWidth) return cellStone;
    if (y < 0) return cellAir;
    final k = keyOf(x, y);
    final m = mods[k];
    if (m != null) return m;
    return _base(x, y);
  }

  int _base(int x, int y) => _generated[keyOf(x, y)] ??= _generate(x, y);

  void set(int x, int y, int cell) {
    if (!inBounds(x, y)) return;
    final k = keyOf(x, y);
    if (cell == _base(x, y)) {
      mods.remove(k);
    } else {
      mods[k] = cell;
    }
  }

  int base(int x, int y) => get(x, y) & baseMask;
  bool isSolid(int x, int y) => base(x, y) != cellAir;
  bool hasLadder(int x, int y) => (get(x, y) & flagLadder) != 0;
  bool hasPillar(int x, int y) => (get(x, y) & flagPillar) != 0;

  int _generate(int x, int y) {
    if (y <= 0) return cellAir;
    final r = math.Random(seed ^ (y * 73856093) ^ (x * 19349663)).nextDouble();
    final layer = (y - 1) ~/ layerHeight;
    int ore(int tier) => cellOreStart + math.min(tier, Ore.values.length - 1);

    // Keep the first few rows friendly: no loose stone right below the surface.
    final stoneChance = y < 4 ? 0.0 : 0.09;
    var t = stoneChance;
    if (r < t) return cellStone;
    t += 0.10;
    if (r < t) return ore(layer);
    t += 0.04;
    if (r < t) return ore(layer + 1);
    t += 0.02;
    if (r < t) return ore(layer + 2);
    return cellDirt;
  }
}
