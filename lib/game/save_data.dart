import 'dart:convert';

import 'config.dart';

/// Everything that persists between sessions.
class SaveData {
  SaveData({
    required this.seed,
    this.money = 0,
    Map<UpgradeKind, int>? levels,
    List<int>? inventory,
    this.prestige = 0,
    double? bonus,
    this.deepest = 0,
    this.bestEver = 0,
    this.autoSell = true,
    this.x = spawnX,
    this.y = 0,
    this.energy = -1,
    this.ladders = -1,
    this.pillars = -1,
    this.destroyers = -1,
    Map<int, int>? mods,
  })  : levels = levels ?? {for (final k in UpgradeKind.values) k: 1},
        inventory = inventory ?? List<int>.filled(Ore.values.length, 0),
        mods = mods ?? <int, int>{},
        // Old saves earned a flat 25% per reboot.
        bonus = bonus ?? 0.25 * prestige;

  int seed;
  int money;
  Map<UpgradeKind, int> levels;
  List<int> inventory; // count per Ore
  int prestige; // number of reboots
  double bonus; // permanent ore bonus, 0.25 = +25%
  int deepest; // deepest this run (reset on reboot)
  int bestEver;
  bool autoSell;

  // Robot state (-1 means "fill to max on load").
  int x;
  int y;
  double energy;
  int ladders;
  int pillars;
  int destroyers;

  Map<int, int> mods;

  Map<String, dynamic> toJson() => {
        'v': 1,
        'seed': seed,
        'money': money,
        'levels': {for (final e in levels.entries) e.key.name: e.value},
        'inventory': inventory,
        'prestige': prestige,
        'bonus': bonus,
        'deepest': deepest,
        'bestEver': bestEver,
        'autoSell': autoSell,
        'x': x,
        'y': y,
        'energy': energy,
        'ladders': ladders,
        'pillars': pillars,
        'destroyers': destroyers,
        'mods': [for (final e in mods.entries) ...[e.key, e.value]],
      };

  /// A copy of this save with a different set of world changes.
  SaveData withMods(Map<int, int> newMods) => SaveData(
        seed: seed,
        money: money,
        levels: levels,
        inventory: inventory,
        prestige: prestige,
        bonus: bonus,
        deepest: deepest,
        bestEver: bestEver,
        autoSell: autoSell,
        x: x,
        y: y,
        energy: energy,
        ladders: ladders,
        pillars: pillars,
        destroyers: destroyers,
        mods: newMods,
      );

  String encode() => jsonEncode(toJson());

  static SaveData? decode(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final lv = (j['levels'] as Map<String, dynamic>?) ?? {};
      final flat = (j['mods'] as List?)?.cast<int>() ?? const <int>[];
      final mods = <int, int>{};
      for (var i = 0; i + 1 < flat.length; i += 2) {
        mods[flat[i]] = flat[i + 1];
      }
      final inv = (j['inventory'] as List?)?.cast<int>() ?? const <int>[];
      return SaveData(
        seed: j['seed'] as int,
        money: j['money'] as int? ?? 0,
        levels: {
          for (final k in UpgradeKind.values) k: (lv[k.name] as int?) ?? 1,
        },
        inventory: [
          for (var i = 0; i < Ore.values.length; i++) i < inv.length ? inv[i] : 0,
        ],
        prestige: j['prestige'] as int? ?? 0,
        bonus: (j['bonus'] as num?)?.toDouble(),
        deepest: j['deepest'] as int? ?? 0,
        bestEver: j['bestEver'] as int? ?? 0,
        autoSell: j['autoSell'] as bool? ?? true,
        x: j['x'] as int? ?? spawnX,
        y: j['y'] as int? ?? 0,
        energy: (j['energy'] as num?)?.toDouble() ?? -1,
        ladders: j['ladders'] as int? ?? -1,
        pillars: j['pillars'] as int? ?? -1,
        destroyers: j['destroyers'] as int? ?? -1,
        mods: mods,
      );
    } catch (_) {
      return null; // corrupt save: caller starts a fresh game
    }
  }
}
