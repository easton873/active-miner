import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'config.dart';
import 'save_data.dart';
import 'world.dart';

enum Phase { playing, dead }

enum DeathCause { crushed, fall, battery, selfDestruct }

class FallingStone {
  FallingStone(this.x, this.y);
  final int x;
  double y; // fractional row (top edge of the stone)
  double vy = 0;
}

/// Pure game logic: no rendering, no Flutter widgets. Driven by [update].
class MinerSim extends ChangeNotifier {
  MinerSim(SaveData save) {
    _apply(save);
  }

  late SaveData data;
  late World world;

  // --- Robot -------------------------------------------------------------
  int x = spawnX;
  int y = 0;
  double energy = 0;
  int ladders = 0;
  int pillars = 0;
  int destroyers = 0;
  Dir facing = Dir.right;
  double drawX = spawnX.toDouble();
  double drawY = 0;

  // --- Mining ------------------------------------------------------------
  int? mineX;
  int? mineY;
  double mineProgress = 0;
  Dir? _mineDir;
  bool get isMining => mineX != null;

  // --- World dynamics ----------------------------------------------------
  final List<FallingStone> falling = [];
  final Map<int, double> stoneTimers = {};

  // --- Status ------------------------------------------------------------
  Phase phase = Phase.playing;
  DeathCause? deathCause;
  int oreLost = 0;
  bool paused = false;
  double time = 0;
  double deathTime = 0;
  double get deathX => drawX;
  double get deathY => drawY;

  String? message;
  double _messageUntil = 0;

  /// Set by the app to persist a snapshot.
  void Function(SaveData)? onSave;

  final List<Dir> _held = [];
  Dir? _pending;
  double _cooldown = 0;
  int _fallCount = 0;
  int _upRun = 0; // consecutive ladder steps climbed up
  int _downRun = 0; // consecutive ladder steps walked down
  bool _underground = false;
  double _notifyAcc = 0;
  double _saveAcc = 0;

  // ---------------------------------------------------------------------
  // Derived stats
  // ---------------------------------------------------------------------

  int level(UpgradeKind k) => data.levels[k]!;
  double _val(UpgradeKind k) => upgradeDefs[k]!.valueAt(level(k));

  double get drillPower => _val(UpgradeKind.drill);
  double get maxEnergy => _val(UpgradeKind.battery);
  int get backpackCap => _val(UpgradeKind.backpack).round();
  int get maxLadders => _val(UpgradeKind.ladders).round();
  int get maxPillars => _val(UpgradeKind.pillars).round();
  int get maxDestroyers => _val(UpgradeKind.destroyers).round();
  int get safeFall => _val(UpgradeKind.shocks).round();

  int get money => data.money;
  int get depth => y;
  int get deepest => data.deepest;
  int get prestige => data.prestige;
  double get oreMultiplier => 1 + data.bonus;
  /// Extra bonus a reboot would add right now (zero if you haven't beaten your
  /// best reboot depth).
  double get rebootGain => math.max(0, rebootBonusFor(data.deepest) - data.bonus);
  bool get onSurface => y == 0;
  int get inventoryCount => data.inventory.fold(0, (a, b) => a + b);
  bool get backpackFull => inventoryCount >= backpackCap;

  int get inventoryValue {
    var total = 0.0;
    for (var i = 0; i < Ore.values.length; i++) {
      total += data.inventory[i] * Ore.values[i].value;
    }
    return (total * oreMultiplier).round();
  }

  bool get canReboot => data.deepest >= rebootDepth;

  /// Depth this run must reach before a reboot raises the bonus.
  int get rebootDepth => math.max(minRebootDepth, 76 + (data.bonus * 100).round());

  // ---------------------------------------------------------------------
  // Setup / persistence
  // ---------------------------------------------------------------------

  void _apply(SaveData save) {
    data = save;
    world = World(save.seed, mods: save.mods);
    x = save.x.clamp(0, worldWidth - 1);
    y = math.max(0, save.y);
    energy = save.energy < 0 ? maxEnergy : math.min(save.energy, maxEnergy);
    ladders = save.ladders < 0 ? maxLadders : save.ladders;
    pillars = save.pillars < 0 ? maxPillars : save.pillars;
    destroyers = save.destroyers < 0 ? maxDestroyers : math.min(save.destroyers, maxDestroyers);
    drawX = x.toDouble();
    drawY = y.toDouble();
    _underground = y > 0;
    falling.clear();
    stoneTimers.clear();
    _held.clear();
    _pending = null;
    _fallCount = 0;
    _upRun = _downRun = 0;
    _cooldown = 0;
    _stopMining();
    phase = Phase.playing;
    // Any stone left hanging over a dug-out cell gets re-checked.
    for (final k in save.mods.keys.toList()) {
      if (world.base(k % worldWidth, k ~/ worldWidth) == cellAir) {
        _checkAbove(k % worldWidth, k ~/ worldWidth);
      }
    }
  }

  SaveData snapshot() {
    data
      ..x = x
      ..y = y
      ..energy = energy
      ..ladders = ladders
      ..pillars = pillars
      ..destroyers = destroyers;
    if (falling.isEmpty) return data;
    // Stones still in flight are saved where they will land, but the live
    // world is left alone so they keep falling normally.
    final mods = Map<int, int>.of(data.mods);
    final landed = <int>{};
    final order = falling.toList()..sort((a, b) => b.y.compareTo(a.y));
    for (final f in order) {
      var row = f.y.ceil();
      while (_stoneCanEnter(f.x, row + 1) && !landed.contains(World.keyOf(f.x, row + 1))) {
        row++;
      }
      final key = World.keyOf(f.x, row);
      landed.add(key);
      mods[key] = cellStone;
    }
    return data.withMods(mods);
  }

  void save() => onSave?.call(snapshot());

  /// Lets the UI request a rebuild after changing [paused] etc.
  void refresh() => notifyListeners();

  void newGame() {
    final seed = math.Random().nextInt(1 << 30);
    _apply(SaveData(seed: seed, autoSell: data.autoSell, bestEver: data.bestEver));
    save();
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Input
  // ---------------------------------------------------------------------

  void pressDir(Dir d) {
    // Pressing a different direction cancels the current mine.
    if (isMining && d != _mineDir) _stopMining();
    _held.remove(d);
    _held.add(d);
    _pending = d;
  }

  void releaseDir(Dir d) => _held.remove(d);

  void releaseAll() {
    _held.clear();
    _pending = null;
  }

  void togglePillar() {
    if (phase != Phase.playing || paused) return;
    if (y == 0) {
      toast('Pillars are for tunnels. Dig down first!');
      return;
    }
    final cell = world.get(x, y);
    if ((cell & flagPillar) != 0) {
      world.set(x, y, cell & ~flagPillar);
      pillars++;
      _checkAbove(x, y);
    } else if (pillars > 0) {
      world.set(x, y, cell | flagPillar);
      pillars--;
      // The stack above is now braced, so any wobble in progress is cancelled.
      for (var row = y - 1; row >= 1 && world.base(x, row) == cellStone; row--) {
        stoneTimers.remove(World.keyOf(x, row));
      }
    } else {
      toast('Out of pillars');
    }
    notifyListeners();
  }

  void selfDestruct() {
    if (phase != Phase.playing || y == 0) return;
    _die(DeathCause.selfDestruct);
  }

  // ---------------------------------------------------------------------
  // Shop actions
  // ---------------------------------------------------------------------

  int upgradeCost(UpgradeKind k) => upgradeDefs[k]!.costFor(level(k));
  bool isMaxed(UpgradeKind k) => level(k) >= upgradeDefs[k]!.maxLevel;
  bool canAfford(UpgradeKind k) => !isMaxed(k) && money >= upgradeCost(k);

  bool buy(UpgradeKind k) {
    if (!canAfford(k)) return false;
    data.money -= upgradeCost(k);
    data.levels[k] = level(k) + 1;
    // Top up consumables so the purchase is felt immediately on the surface.
    if (onSurface) _restock();
    save();
    notifyListeners();
    return true;
  }

  int sellAll() {
    final total = inventoryValue;
    if (total > 0) {
      data.money += total;
      data.inventory.fillRange(0, data.inventory.length, 0);
      save();
      notifyListeners();
    }
    return total;
  }

  void setAutoSell(bool v) {
    data.autoSell = v;
    notifyListeners();
  }

  /// Prestige: wipe progress for a permanent ore-value bonus.
  void reboot() {
    if (!canReboot) return;
    final next = SaveData(
      seed: math.Random().nextInt(1 << 30),
      prestige: data.prestige + 1,
      bonus: rebootBonusFor(data.deepest),
      bestEver: data.bestEver,
      autoSell: data.autoSell,
    );
    _apply(next);
    toast('Rebooted! Ore now sells for ${(oreMultiplier * 100).round()}%.');
    save();
    notifyListeners();
  }

  void respawn() {
    if (phase != Phase.dead) return;
    x = spawnX;
    y = 0;
    drawX = x.toDouble();
    drawY = 0;
    phase = Phase.playing;
    _underground = false;
    _fallCount = 0;
    _upRun = _downRun = 0;
    _cooldown = 0;
    releaseAll();
    _arriveSurface();
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Main loop
  // ---------------------------------------------------------------------

  void update(double dt) {
    dt = math.min(dt, 0.05);
    final k = math.min(1.0, dt * 22);
    if (phase == Phase.playing) {
      drawX += (x - drawX) * k;
      drawY += (y - drawY) * k;
    }
    if (paused) return;

    time += dt;
    _updateStoneTimers(dt);
    _updateFalling(dt);
    if (phase == Phase.playing) _updateRobot(dt);

    _notifyAcc += dt;
    if (_notifyAcc >= 0.1) {
      _notifyAcc = 0;
      if (message != null && time > _messageUntil) message = null;
      notifyListeners();
    }
    _saveAcc += dt;
    if (_saveAcc >= 20) {
      _saveAcc = 0;
      if (phase == Phase.playing && onSurface) save();
    }
  }

  void _updateRobot(double dt) {
    _cooldown -= dt;

    if (_cooldown <= 0) {
      if (_shouldFall()) {
        y++;
        _fallCount++;
        _upRun = _downRun = 0;
        _cooldown = fallInterval;
        _stopMining();
        _noteDepth();
        return;
      } else if (_fallCount > 0) {
        final f = _fallCount;
        _fallCount = 0;
    _upRun = _downRun = 0;
        if (f > safeFall) {
          _die(DeathCause.fall);
          return;
        }
      }
    }
    if (_cooldown > 0) return;

    // With no input, a started mine carries on until the block is gone.
    final input = _pending ?? (_held.isEmpty ? null : _held.last);
    final dir = input ?? _mineDir;
    _pending = null;
    if (dir == null) return;
    if (dir == Dir.left || dir == Dir.right) facing = dir;

    final tx = x + dir.dx;
    final ty = y + dir.dy;
    if (!world.inBounds(tx, ty) || tx < 0 || tx >= worldWidth) {
      _stopMining();
      return;
    }

    if (world.isSolid(tx, ty)) {
      _mine(tx, ty, dir, dt);
      return;
    }
    _stopMining();
    if (input == null) return; // nothing to move into without a fresh input

    if (dir == Dir.up && !world.hasLadder(x, y)) {
      if (ladders <= 0) {
        toast('Out of ladders!');
        return;
      }
      ladders--;
      world.set(x, y, world.get(x, y) | flagLadder);
    }

    final wasSurface = y == 0;
    x = tx;
    y = ty;
    _cooldown = moveInterval;
    if (!(wasSurface && y == 0)) _spend(energyPerStep);
    _noteDepth();
    if (dir == Dir.up) {
      _upRun++;
      _downRun = 0;
    } else if (dir == Dir.down && world.hasLadder(x, y)) {
      _downRun++;
      _upRun = 0;
    } else {
      _upRun = _downRun = 0;
    }
    if (y == 0 && _underground) _arriveSurface();
  }

  // --- Ladder jumps ------------------------------------------------------

  /// Row you would reach by climbing the existing ladder straight up.
  int get _jumpUpTarget {
    var yy = y;
    while (yy > 0 && world.hasLadder(x, yy) && !world.isSolid(x, yy - 1)) {
      yy--;
    }
    return yy;
  }

  /// Row you would reach by walking down the existing ladder.
  int get _jumpDownTarget {
    var yy = y;
    while (world.hasLadder(x, yy) &&
        !world.isSolid(x, yy + 1) &&
        world.hasLadder(x, yy + 1)) {
      yy++;
    }
    return yy;
  }

  bool get _canAct => phase == Phase.playing && !paused;

  /// Offered after climbing more than two ladder rungs in a row.
  bool get canJumpUp =>
      _canAct && _upRun > 2 && world.hasLadder(x, y) && _jumpUpTarget < y;

  /// Offered after walking down more than two ladder rungs in a row.
  bool get canJumpDown =>
      _canAct && _downRun > 2 && world.hasLadder(x, y) && _jumpDownTarget > y;

  void jumpToTop() {
    if (canJumpUp) _jumpTo(_jumpUpTarget);
  }

  void jumpToBottom() {
    if (canJumpDown) _jumpTo(_jumpDownTarget);
  }

  /// Teleports along the ladder, charging the battery for every step as if the
  /// whole way had been walked.
  void _jumpTo(int target) {
    final step = target > y ? 1 : -1;
    _stopMining();
    _pending = null;
    while (y != target) {
      y += step;
      final reached = y;
      _spend(energyPerStep);
      if (phase != Phase.playing) {
        drawY = reached.toDouble(); // blow up where the battery gave out
        notifyListeners();
        return;
      }
    }
    _upRun = _downRun = 0;
    _cooldown = moveInterval;
    _noteDepth();
    if (y == 0 && _underground) _arriveSurface();
    notifyListeners();
  }

  bool _shouldFall() {
    if (y == 0) return false;
    if (world.hasLadder(x, y)) return false;
    if (world.isSolid(x, y + 1)) return false;
    if (world.hasLadder(x, y + 1)) return false;
    return true;
  }

  void _noteDepth() {
    if (y > 0) _underground = true;
    if (y > data.deepest) data.deepest = y;
    if (y > data.bestEver) data.bestEver = y;
  }

  // --- Mining ------------------------------------------------------------

  void _stopMining() {
    mineX = null;
    mineY = null;
    mineProgress = 0;
    _mineDir = null;
  }

  void _mine(int tx, int ty, Dir dir, double dt) {
    final cell = world.get(tx, ty);
    final isStone = (cell & baseMask) == cellStone;
    if (isStone && destroyers <= 0) {
      toast('Need a stone destroyer! Buy more in the shop.');
      _stopMining();
      return;
    }
    if (mineX != tx || mineY != ty) {
      mineX = tx;
      mineY = ty;
      _mineDir = dir;
      mineProgress = 0;
    }
    mineProgress += dt * drillPower / hardness(ty, cell);
    if (mineProgress < 1) return;

    final b = cell & baseMask;
    if (b >= cellOreStart) {
      if (backpackFull) {
        toast('Backpack full! Ore lost.');
      } else {
        data.inventory[b - cellOreStart]++;
      }
    }
    if (isStone) destroyers--;
    world.set(tx, ty, cellAir);
    _stopMining();
    _cooldown = 0.03;
    _checkAbove(tx, ty);
    _spend(energyPerBlock);
  }

  // --- Energy ------------------------------------------------------------

  void _spend(double amount) {
    if (y == 0) return;
    energy -= amount;
    if (energy <= 0 && phase == Phase.playing) {
      energy = 0;
      _die(DeathCause.battery);
    }
  }

  // --- Stones ------------------------------------------------------------

  /// A cell at [cx],[cy] just became empty: the whole stack of stones above it
  /// is now loose, and starts wobbling together.
  void _checkAbove(int cx, int cy) {
    // A pillar (or anything solid) in the cell holds the stack up: no wobble.
    if (!_stoneCanEnter(cx, cy)) return;
    final stack = <int>[];
    for (var row = cy - 1; row >= 1 && world.base(cx, row) == cellStone; row--) {
      stack.add(World.keyOf(cx, row));
    }
    if (stack.isEmpty) return;
    var t = stoneWarnTime;
    for (final k in stack) {
      t = math.min(t, stoneTimers[k] ?? stoneWarnTime);
    }
    for (final k in stack) {
      stoneTimers[k] = t; // bottom first, so they release in order
    }
  }

  void _updateStoneTimers(double dt) {
    if (stoneTimers.isEmpty) return;
    final expired = <int>[];
    for (final key in stoneTimers.keys.toList()) {
      final left = stoneTimers[key]! - dt;
      if (left > 0) {
        stoneTimers[key] = left;
      } else {
        stoneTimers.remove(key);
        expired.add(key);
      }
    }
    // Lowest stones first so the ones above find their cell already free.
    expired.sort((a, b) => b.compareTo(a));
    for (final key in expired) {
      // Releasing a lower stone re-arms the ones above it; this stone is being
      // handled now, so drop any such timer or it would wobble again later.
      stoneTimers.remove(key);
      final sx = key % worldWidth;
      final sy = key ~/ worldWidth;
      if (world.base(sx, sy) == cellStone && _stoneCanEnter(sx, sy + 1)) {
        world.set(sx, sy, cellAir);
        falling.add(FallingStone(sx, sy.toDouble()));
        _checkAbove(sx, sy);
      }
    }
  }

  bool _stoneCanEnter(int sx, int sy) =>
      !world.isSolid(sx, sy) && !world.hasPillar(sx, sy);

  /// A falling stone's top edge is [FallingStone.y]; it overlaps every cell
  /// from floor(y) to ceil(y). It may only creep into a new row if that row
  /// is free, so it never visually sinks into the block it lands on.
  void _updateFalling(double dt) {
    if (falling.isEmpty) return;
    final order = falling.toList()..sort((a, b) => b.y.compareTo(a.y));
    for (final f in order) {
      f.vy = math.min(f.vy + 40 * dt, 16);
      final target = f.y + f.vy * dt;
      var row = f.y.ceil(); // lowest cell currently overlapped
      var landed = false;
      while (row < target.ceil()) {
        if (!_stoneCanEnter(f.x, row + 1)) {
          landed = true;
          break;
        }
        row++;
        // Falling stones smash ladders in their way.
        final c = world.get(f.x, row);
        if ((c & flagLadder) != 0) world.set(f.x, row, c & ~flagLadder);
        if (phase == Phase.playing && x == f.x && y == row) {
          _die(DeathCause.crushed);
        }
      }
      if (landed) {
        world.set(f.x, row, cellStone);
        falling.remove(f);
      } else {
        f.y = target;
      }
    }
  }

  // --- Surface / death ---------------------------------------------------

  void _restock() {
    energy = maxEnergy;
    ladders = maxLadders;
    pillars = maxPillars;
    destroyers = maxDestroyers;
  }

  void _arriveSurface() {
    _underground = false;
    _restock();
    _stopMining();
    if (data.autoSell) {
      final got = sellAll();
      if (got > 0) toast('Sold ore for \$$got');
    }
    save();
  }

  void _die(DeathCause cause) {
    if (phase == Phase.dead) return;
    phase = Phase.dead;
    deathCause = cause;
    deathTime = time;
    releaseAll();
    _stopMining();
    final before = inventoryCount;
    // Dying underground always costs the whole inventory.
    data.inventory.fillRange(0, data.inventory.length, 0);
    oreLost = before - inventoryCount;
    // The sprite stays where the robot died (drawX/drawY); logic resets.
    x = spawnX;
    y = 0;
    save();
    notifyListeners();
  }

  // --- Messages ----------------------------------------------------------

  void toast(String text) {
    if (message == text && time < _messageUntil) return;
    message = text;
    _messageUntil = time + 2.2;
  }
}
