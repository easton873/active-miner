import 'package:active_miner/game/config.dart';
import 'package:active_miner/game/miner_sim.dart';
import 'package:active_miner/game/save_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs the sim for [seconds] of game time.
void run(MinerSim s, double seconds) {
  for (var t = 0.0; t < seconds; t += 0.016) {
    s.update(0.016);
  }
}

MinerSim fresh({int seed = 7}) {
  final s = MinerSim(SaveData(seed: seed));
  // Make mining quick and deterministic for tests.
  s.data.levels[UpgradeKind.drill] = 20;
  return s;
}

/// Clears a vertical shaft of solid cells so tests are not at the mercy of RNG.
void carve(MinerSim s, int x, int fromY, int toY) {
  for (var y = fromY; y <= toY; y++) {
    s.world.set(x, y, cellAir);
  }
}

void main() {
  test('digging down collects ore and moves the robot', () {
    final s = fresh();
    s.pressDir(Dir.down);
    run(s, 6);
    expect(s.y, greaterThan(2));
    expect(s.energy, lessThan(s.maxEnergy));
    s.releaseAll();
  });

  test('robot does not walk off the world', () {
    final s = fresh();
    s.pressDir(Dir.left);
    run(s, 10);
    expect(s.x, 0);
    expect(s.y, 0);
  });

  test('falling too far kills, short falls do not', () {
    final s = fresh();
    s.data.levels[UpgradeKind.shocks] = 1; // safe fall = 3
    carve(s, spawnX, 1, 3);
    s.y = 0;
    s.pressDir(Dir.down);
    s.releaseDir(Dir.down);
    run(s, 2);
    expect(s.phase, Phase.playing);

    final s2 = fresh();
    s2.data.levels[UpgradeKind.shocks] = 1;
    carve(s2, spawnX, 1, 12);
    s2.pressDir(Dir.down);
    s2.releaseDir(Dir.down);
    run(s2, 3);
    expect(s2.phase, Phase.dead);
    expect(s2.deathCause, DeathCause.fall);
  });

  test('climbing consumes a ladder per step and returns to the surface', () {
    final s = fresh();
    carve(s, spawnX, 1, 3);
    s.y = 3;
    s.drawY = 3;
    s.world.set(spawnX, 3, cellAir | flagLadder);
    s.pressDir(Dir.up);
    run(s, 4);
    expect(s.y, 0);
    // Arriving restocks.
    expect(s.ladders, s.maxLadders);
  });

  test('loose stone falls after mining below it and crushes the robot', () {
    final s = fresh();
    for (var y = 1; y <= 8; y++) {
      s.world.set(spawnX, y, cellDirt);
    }
    s.world.set(spawnX, 5, cellStone);
    s.world.set(spawnX, 6, cellAir);
    s.world.set(spawnX, 7, cellAir | flagLadder); // robot hangs here
    s.y = 7;
    s.drawY = 7;
    s.stoneTimers[spawnX + 5 * worldWidth] = 0.1;
    run(s, 3);
    expect(s.phase, Phase.dead);
    expect(s.deathCause, DeathCause.crushed);
  });

  test('a pillar protects the cell from falling stone', () {
    final s = fresh();
    for (var y = 1; y <= 8; y++) {
      s.world.set(spawnX, y, cellDirt);
    }
    s.world.set(spawnX, 5, cellStone);
    s.world.set(spawnX, 6, cellAir | flagPillar);
    s.y = 6;
    s.drawY = 6;
    s.world.set(spawnX, 7, cellDirt);
    s.stoneTimers[spawnX + 5 * worldWidth] = 0.1;
    run(s, 3);
    expect(s.phase, Phase.playing);
    expect(s.world.base(spawnX, 5), cellStone);
  });

  test('stone settles on solid ground', () {
    final s = fresh();
    for (var y = 1; y <= 10; y++) {
      s.world.set(spawnX + 3, y, cellDirt);
    }
    s.world.set(spawnX + 3, 3, cellStone);
    for (var y = 4; y <= 7; y++) {
      s.world.set(spawnX + 3, y, cellAir);
    }
    s.stoneTimers[(spawnX + 3) + 3 * worldWidth] = 0.1;
    run(s, 3);
    expect(s.world.base(spawnX + 3, 7), cellStone);
    expect(s.world.base(spawnX + 3, 3), cellAir);
    expect(s.falling, isEmpty);
  });

  test('battery depletion recalls the robot and loses all the ore', () {
    final s = fresh();
    s.data.inventory[0] = 10;
    s.y = 5;
    s.energy = 0.1;
    s.world.set(spawnX, 5, cellAir | flagLadder);
    s.world.set(spawnX, 6, cellDirt);
    s.pressDir(Dir.right);
    s.world.set(spawnX + 1, 5, cellDirt);
    run(s, 3);
    expect(s.phase, Phase.dead);
    expect(s.deathCause, DeathCause.battery);
    expect(s.data.inventory[0], 0);
    s.respawn();
    expect(s.y, 0);
    expect(s.energy, s.maxEnergy);
  });

  test('selling, buying and prestige math', () {
    final s = fresh();
    s.data.inventory[Ore.ruby.index] = 2;
    expect(s.inventoryValue, 360);
    expect(s.sellAll(), 360);
    expect(s.money, 360);
    final cost = s.upgradeCost(UpgradeKind.backpack);
    expect(s.buy(UpgradeKind.backpack), isTrue);
    expect(s.money, 360 - cost);
    expect(s.level(UpgradeKind.backpack), 2);
    s.data.deepest = 99;
    expect(s.canReboot, isFalse);
    s.data.deepest = 100;
    expect(s.canReboot, isTrue);
    s.reboot();
    expect(s.prestige, 1);
    expect(s.money, 0);
    expect(s.level(UpgradeKind.backpack), 1);
    expect(s.oreMultiplier, closeTo(1.25, 1e-9));
    // Matching your best depth again is not enough...
    s.data.deepest = 100;
    expect(s.canReboot, isFalse);
    // ...one more metre adds just 1%.
    s.data.deepest = 101;
    expect(s.canReboot, isTrue);
    s.reboot();
    expect(s.oreMultiplier, closeTo(1.26, 1e-9));
    expect(rebootBonusFor(150), closeTo(0.75, 1e-9));
    expect(rebootBonusFor(175), closeTo(1.0, 1e-9));
  });

  test('save data round-trips', () {
    final s = fresh();
    s.world.set(spawnX, 1, cellAir);
    s.data.money = 123;
    s.data.inventory[2] = 4;
    final json = s.snapshot().encode();
    final back = SaveData.decode(json)!;
    expect(back.money, 123);
    expect(back.inventory[2], 4);
    expect(back.mods, s.data.mods);
    expect(SaveData.decode('not json'), isNull);
  });

  test('tap keeps mining after release, second tap steps in', () {
    final s = fresh();
    s.data.levels[UpgradeKind.drill] = 1;
    s.world.set(spawnX, 1, cellDirt);
    s.pressDir(Dir.down);
    s.releaseDir(Dir.down);
    run(s, 0.05);
    expect(s.isMining, isTrue);
    run(s, 3);
    expect(s.world.base(spawnX, 1), cellAir);
    expect(s.y, 0); // did not move in by itself
    s.pressDir(Dir.down);
    s.releaseDir(Dir.down);
    run(s, 0.3);
    expect(s.y, greaterThanOrEqualTo(1));
  });

  test('pressing another direction cancels the mine', () {
    final s = fresh();
    s.data.levels[UpgradeKind.drill] = 1;
    s.world.set(spawnX, 1, cellDirt);
    s.pressDir(Dir.down);
    s.releaseDir(Dir.down);
    run(s, 0.1);
    expect(s.isMining, isTrue);
    s.pressDir(Dir.left);
    s.releaseDir(Dir.left);
    run(s, 0.1);
    expect(s.x, spawnX - 1);
    expect(s.world.base(spawnX, 1), cellDirt);
  });

  test('stone needs and consumes a destroyer', () {
    final s = fresh();
    expect(s.maxDestroyers, 0);
    s.world.set(spawnX, 1, cellStone);
    s.destroyers = 0;
    s.pressDir(Dir.down);
    run(s, 3);
    expect(s.world.base(spawnX, 1), cellStone);
    s.releaseAll();
    s.destroyers = 2;
    s.pressDir(Dir.down);
    s.releaseDir(Dir.down);
    run(s, 3);
    expect(s.world.base(spawnX, 1), isNot(cellStone));
    expect(s.destroyers, 1);
    s.releaseAll();
  });

  MinerSim ladderShaft() {
    final s = fresh();
    for (var y = 1; y <= 11; y++) {
      s.world.set(spawnX, y, cellDirt);
    }
    for (var y = 3; y <= 10; y++) {
      s.world.set(spawnX, y, cellAir | flagLadder);
    }
    return s;
  }

  test('jump to top appears after climbing and costs the same battery', () {
    final s = ladderShaft();
    s.y = 10;
    s.drawY = 10;
    expect(s.canJumpUp, isFalse);
    s.pressDir(Dir.up);
    run(s, 0.5);
    s.releaseAll();
    expect(s.canJumpUp, isTrue);
    final from = s.y;
    final before = s.energy;
    s.jumpToTop();
    expect(s.y, 3);
    expect(before - s.energy, closeTo((from - 3) * energyPerStep, 1e-9));
    expect(s.canJumpUp, isFalse);
  });

  test('jump to bottom appears after walking down a ladder', () {
    final s = ladderShaft();
    s.y = 3;
    s.drawY = 3;
    s.pressDir(Dir.down);
    run(s, 0.5);
    s.releaseAll();
    expect(s.canJumpDown, isTrue);
    final from = s.y;
    final before = s.energy;
    s.jumpToBottom();
    expect(s.y, 10);
    expect(before - s.energy, closeTo((10 - from) * energyPerStep, 1e-9));
  });

  test('a stack of stones wobbles and falls together, never past its landing', () {
    final s = fresh();
    const col = spawnX;
    for (var y = 1; y <= 8; y++) {
      s.world.set(col, y, cellDirt);
      s.world.set(col + 1, y, cellDirt);
    }
    for (var y = 3; y <= 5; y++) {
      s.world.set(col, y, cellStone);
    }
    // Robot stands beside the dirt cell under the stack.
    s.world.set(col + 1, 6, cellAir | flagLadder);
    s.y = 6;
    s.drawY = 6;
    s.x = col + 1;
    s.drawX = (col + 1).toDouble();
    s.pressDir(Dir.left);
    s.releaseDir(Dir.left);
    // Wait for the dirt to break.
    var guard = 0;
    while (s.world.base(col, 6) != cellAir && guard++ < 500) {
      s.update(0.016);
    }
    expect(s.world.base(col, 6), cellAir);
    // All three stones are loose at the same moment.
    for (var y = 3; y <= 5; y++) {
      expect(s.stoneTimers.containsKey(col + y * worldWidth), isTrue);
    }
    var maxY = 0.0;
    for (var t = 0.0; t < 4; t += 0.016) {
      s.update(0.016);
      for (final f in s.falling) {
        if (f.y > maxY) maxY = f.y;
      }
      // Once everything has landed nothing may start wobbling again.
      if (maxY > 0 && s.falling.isEmpty) {
        expect(s.stoneTimers, isEmpty);
      }
    }
    expect(s.falling, isEmpty);
    // Nothing left wobbling after the landing.
    expect(s.stoneTimers, isEmpty);
    for (var y = 4; y <= 6; y++) {
      expect(s.world.base(col, y), cellStone);
    }
    expect(s.world.base(col, 3), cellAir);
    expect(maxY, lessThanOrEqualTo(6.0));
  });

  test('a stone that crushes the robot is not frozen mid-air by the death save', () {
    final s = fresh();
    const col = spawnX;
    for (var y = 1; y <= 10; y++) {
      s.world.set(col, y, cellDirt);
    }
    s.world.set(col, 3, cellStone);
    for (var y = 4; y <= 9; y++) {
      s.world.set(col, y, cellAir | flagLadder);
    }
    s.y = 8;
    s.drawY = 8;
    s.stoneTimers[col + 3 * worldWidth] = 0.1;
    var saved = SaveData(seed: 0);
    s.onSave = (d) => saved = SaveData.decode(d.encode())!;
    var guard = 0;
    while (s.phase == Phase.playing && guard++ < 600) {
      s.update(0.016);
    }
    expect(s.deathCause, DeathCause.crushed);
    // The saved world already has the stone resting on the floor.
    expect(saved.mods[col + 9 * worldWidth], cellStone);
    run(s, 3);
    expect(s.falling, isEmpty);
    expect(s.world.base(col, 9), cellStone);
    for (var y = 3; y <= 8; y++) {
      expect(s.world.base(col, y), cellAir);
    }
  });

  test('a stone held up by a pillar does not wobble on load or when braced', () {
    final s = fresh();
    const col = spawnX;
    for (var y = 1; y <= 8; y++) {
      s.world.set(col, y, cellDirt);
    }
    s.world.set(col, 5, cellStone);
    s.world.set(col, 6, cellAir | flagPillar);
    // Reloading the save re-checks hanging stones.
    final loaded = MinerSim(SaveData.decode(s.snapshot().encode())!);
    expect(loaded.stoneTimers, isEmpty);

    // Placing a pillar under a wobbling stone calms it.
    final s2 = fresh();
    for (var y = 1; y <= 8; y++) {
      s2.world.set(col, y, cellDirt);
    }
    s2.world.set(col, 5, cellStone);
    s2.world.set(col, 6, cellAir);
    s2.y = 6;
    s2.drawY = 6;
    s2.stoneTimers[col + 5 * worldWidth] = 1.0;
    s2.togglePillar();
    expect(s2.stoneTimers, isEmpty);
  });
}
