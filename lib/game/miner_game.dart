import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart' hide World;
import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection, FontWeight, LinearGradient, RadialGradient, Alignment;

import 'config.dart';
import 'miner_sim.dart';
import 'world.dart';

const double tile = 48;

/// Flame wrapper: owns the camera and renders a [MinerSim].
class MinerGame extends FlameGame {
  MinerGame(this.sim);

  final MinerSim sim;
  late final ui.Image dirtImage;
  late final ui.Image stoneImage;

  @override
  ui.Color backgroundColor() => const ui.Color(0xFF120D0A);

  @override
  Future<void> onLoad() async {
    dirtImage = await images.load('dirt.png');
    stoneImage = await images.load('stone.png');
    camera.viewfinder.anchor = Anchor.center;
    world.add(_Scene());
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    // Always show at least ~9 tiles on the short side.
    final short = math.min(size.x, size.y);
    camera.viewfinder.zoom = short / (9.5 * tile);
  }

  @override
  void update(double dt) {
    super.update(dt);
    sim.update(dt);
    camera.viewfinder.position = Vector2(
      (sim.drawX + 0.5) * tile,
      (sim.drawY + 0.5) * tile,
    );
  }
}

class _Particle {
  _Particle(this.x, this.y, this.vx, this.vy, this.color, this.life);
  double x, y, vx, vy, life;
  final ui.Color color;
}

class _Scene extends Component with HasGameReference<MinerGame> {
  final _paint = ui.Paint();
  final List<_Particle> _particles = [];
  final math.Random _rng = math.Random();
  double _dustAcc = 0;
  final Map<String, TextPainter> _text = {};

  MinerSim get sim => game.sim;

  @override
  void update(double dt) {
    if (sim.paused) return;
    // Dust while drilling.
    if (sim.isMining) {
      _dustAcc += dt * 40;
      while (_dustAcc >= 1) {
        _dustAcc -= 1;
        final cx = (sim.mineX! + 0.5) * tile;
        final cy = (sim.mineY! + 0.5) * tile;
        final cell = sim.world.get(sim.mineX!, sim.mineY!);
        _particles.add(_Particle(
          cx + (_rng.nextDouble() - 0.5) * tile * 0.6,
          cy + (_rng.nextDouble() - 0.5) * tile * 0.6,
          (_rng.nextDouble() - 0.5) * 90,
          -40 - _rng.nextDouble() * 70,
          _particleColor(cell),
          0.5,
        ));
      }
    }
    for (final p in _particles) {
      p.life -= dt;
      p.vy += 300 * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
    }
    _particles.removeWhere((p) => p.life <= 0);
  }

  ui.Color _particleColor(int cell) {
    final b = cell & baseMask;
    if (b == cellStone) return const ui.Color(0xFF9E9E9E);
    if (b >= cellOreStart) return Ore.values[b - cellOreStart].color;
    return const ui.Color(0xFF8D6E63);
  }

  @override
  void render(ui.Canvas canvas) {
    final r = game.camera.visibleWorldRect;
    final x0 = (r.left / tile).floor() - 1;
    final x1 = (r.right / tile).ceil() + 1;
    final y0 = (r.top / tile).floor() - 1;
    final y1 = (r.bottom / tile).ceil() + 1;

    _drawSky(canvas, r);

    // Cave backdrop.
    _paint.color = const ui.Color(0xFF1F1611);
    canvas.drawRect(ui.Rect.fromLTRB(r.left, tile, r.right, r.bottom), _paint);

    for (var y = math.max(1, y0); y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        _drawTile(canvas, x, y);
      }
    }

    _drawSurfaceProps(canvas);
    _drawFallingStones(canvas);
    _drawRobot(canvas);
    _drawParticles(canvas);
    _drawLight(canvas, r);
  }

  // --- Background --------------------------------------------------------

  void _drawSky(ui.Canvas canvas, ui.Rect r) {
    final sky = ui.Rect.fromLTRB(r.left, math.min(r.top, -8 * tile), r.right, tile);
    _paint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [ui.Color(0xFF4FA3E0), ui.Color(0xFFBFE3F7)],
    ).createShader(ui.Rect.fromLTRB(0, -8 * tile, 1, tile));
    canvas.drawRect(sky, _paint);
    _paint.shader = null;
  }

  // --- Tiles -------------------------------------------------------------

  void _drawTile(ui.Canvas canvas, int x, int y) {
    final rect = ui.Rect.fromLTWH(x * tile, y * tile, tile, tile);
    if (x < 0 || x >= worldWidth) {
      _paint.color = const ui.Color(0xFF0B0807);
      canvas.drawRect(rect, _paint);
      if (x == -1 && y % 10 == 0) {
        _label(canvas, '${y}m', rect.center, 13, const ui.Color(0x99FFFFFF));
      }
      return;
    }
    final cell = sim.world.get(x, y);
    final b = cell & baseMask;

    ui.Offset wobble = ui.Offset.zero;
    if (b == cellStone && sim.stoneTimers.containsKey(World.keyOf(x, y))) {
      wobble = ui.Offset(math.sin(sim.time * 60) * 2.2, 0);
    }
    canvas.save();
    canvas.translate(wobble.dx, wobble.dy);

    if (b == cellAir) {
      // Subtle variation so tunnels are not a flat colour.
      final v = ((x * 7 + y * 13) % 4);
      _paint.color = ui.Color.fromARGB(18 + v * 6, 0, 0, 0);
      canvas.drawRect(rect, _paint);
    } else if (b == cellStone) {
      _blit(canvas, game.stoneImage, rect);
      _paint.color = const ui.Color(0x33FFFFFF);
      canvas.drawRect(ui.Rect.fromLTWH(rect.left, rect.top, tile, 4), _paint);
      canvas.drawRect(ui.Rect.fromLTWH(rect.left, rect.top, 4, tile), _paint);
      _paint.color = const ui.Color(0x44000000);
      canvas.drawRect(ui.Rect.fromLTWH(rect.left, rect.bottom - 4, tile, 4), _paint);
      canvas.drawRect(ui.Rect.fromLTWH(rect.right - 4, rect.top, 4, tile), _paint);
      if (wobble != ui.Offset.zero) {
        _paint.color = const ui.Color(0x33FF5252);
        canvas.drawRect(rect, _paint);
      }
    } else {
      _blit(canvas, game.dirtImage, rect);
      if (y == 1) {
        _paint.color = const ui.Color(0xFF4CAF50);
        canvas.drawRect(ui.Rect.fromLTWH(rect.left, rect.top, tile, 6), _paint);
      }
      if (b >= cellOreStart) {
        _drawGems(canvas, rect, x, y, Ore.values[b - cellOreStart]);
      }
    }
    canvas.restore();

    if ((cell & flagLadder) != 0) _drawLadder(canvas, rect);
    if ((cell & flagPillar) != 0) _drawPillar(canvas, rect);

    // Crack overlay for the block being drilled.
    if (sim.isMining && sim.mineX == x && sim.mineY == y) {
      _drawCracks(canvas, rect, sim.mineProgress);
    }
  }

  void _blit(ui.Canvas canvas, ui.Image img, ui.Rect dst) {
    final src = ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    _paint.color = const ui.Color(0xFFFFFFFF);
    canvas.drawImageRect(img, src, dst, _paint);
  }

  void _drawGems(ui.Canvas canvas, ui.Rect rect, int x, int y, Ore ore) {
    final layout = (x * 31 + y * 17) % 3;
    const layouts = [
      [ui.Offset(0.3, 0.35), ui.Offset(0.68, 0.45), ui.Offset(0.45, 0.75)],
      [ui.Offset(0.65, 0.3), ui.Offset(0.3, 0.55), ui.Offset(0.7, 0.72)],
      [ui.Offset(0.25, 0.3), ui.Offset(0.6, 0.38), ui.Offset(0.38, 0.72)],
    ];
    final radii = [0.16, 0.2, 0.14];
    for (var i = 0; i < 3; i++) {
      final c = layouts[layout][i];
      _gem(canvas, rect.left + c.dx * tile, rect.top + c.dy * tile, radii[i] * tile, ore.color);
    }
  }

  void _gem(ui.Canvas canvas, double cx, double cy, double r, ui.Color color) {
    final path = ui.Path()
      ..moveTo(cx - r * 0.55, cy - r)
      ..lineTo(cx + r * 0.55, cy - r)
      ..lineTo(cx + r, cy - r * 0.2)
      ..lineTo(cx, cy + r)
      ..lineTo(cx - r, cy - r * 0.2)
      ..close();
    _paint.color = color;
    canvas.drawPath(path, _paint);
    // Light facet on the crown.
    final crown = ui.Path()
      ..moveTo(cx - r * 0.55, cy - r)
      ..lineTo(cx + r * 0.55, cy - r)
      ..lineTo(cx + r, cy - r * 0.2)
      ..lineTo(cx - r, cy - r * 0.2)
      ..close();
    _paint.color = const ui.Color(0x55FFFFFF);
    canvas.drawPath(crown, _paint);
    _paint
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const ui.Color(0x88000000);
    canvas.drawPath(path, _paint);
    _paint.style = ui.PaintingStyle.fill;
    _paint.color = const ui.Color(0xCCFFFFFF);
    canvas.drawCircle(ui.Offset(cx - r * 0.3, cy - r * 0.55), r * 0.14, _paint);
  }

  void _drawLadder(ui.Canvas canvas, ui.Rect rect) {
    _paint.color = const ui.Color(0xFFD7B27A);
    canvas.drawRect(ui.Rect.fromLTWH(rect.left + tile * 0.22, rect.top, 5, tile), _paint);
    canvas.drawRect(ui.Rect.fromLTWH(rect.right - tile * 0.22 - 5, rect.top, 5, tile), _paint);
    _paint.color = const ui.Color(0xFFB88A4A);
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(
        ui.Rect.fromLTWH(rect.left + tile * 0.22, rect.top + 4 + i * tile / 4, tile * 0.56 + 5, 4),
        _paint,
      );
    }
  }

  void _drawPillar(ui.Canvas canvas, ui.Rect rect) {
    _paint.color = const ui.Color(0xFF78909C);
    canvas.drawRect(
        ui.Rect.fromLTWH(rect.left + tile * 0.36, rect.top, tile * 0.28, tile), _paint);
    _paint.color = const ui.Color(0xFF546E7A);
    canvas.drawRect(
        ui.Rect.fromLTWH(rect.left + tile * 0.12, rect.top, tile * 0.76, tile * 0.14), _paint);
    canvas.drawRect(
        ui.Rect.fromLTWH(rect.left + tile * 0.12, rect.bottom - tile * 0.14, tile * 0.76, tile * 0.14),
        _paint);
    _paint
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const ui.Color(0xFF455A64);
    canvas.drawLine(ui.Offset(rect.left + tile * 0.38, rect.top + tile * 0.2),
        ui.Offset(rect.left + tile * 0.62, rect.top + tile * 0.5), _paint);
    canvas.drawLine(ui.Offset(rect.left + tile * 0.62, rect.top + tile * 0.5),
        ui.Offset(rect.left + tile * 0.38, rect.top + tile * 0.8), _paint);
    _paint.style = ui.PaintingStyle.fill;
  }

  void _drawCracks(ui.Canvas canvas, ui.Rect rect, double progress) {
    _paint.color = ui.Color.fromARGB((progress * 110).round(), 0, 0, 0);
    canvas.drawRect(rect, _paint);
    _paint
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const ui.Color(0xCC000000);
    final n = 1 + (progress * 5).floor();
    final c = rect.center;
    for (var i = 0; i < n; i++) {
      final a = i * 1.3 + 0.4;
      final len = tile * (0.25 + 0.2 * progress);
      canvas.drawLine(c, c + ui.Offset(math.cos(a) * len, math.sin(a) * len), _paint);
    }
    _paint.style = ui.PaintingStyle.fill;
  }

  // --- Surface -----------------------------------------------------------

  void _drawSurfaceProps(ui.Canvas canvas) {
    // Shop building at the spawn point.
    final left = (spawnX - 2) * tile;
    final top = -1 * tile;
    _paint.color = const ui.Color(0xFF8D6E63);
    canvas.drawRect(ui.Rect.fromLTWH(left, top + tile * 0.5, tile * 4, tile * 1.5), _paint);
    _paint.color = const ui.Color(0xFFC62828);
    canvas.drawPath(
      ui.Path()
        ..moveTo(left - 8, top + tile * 0.5)
        ..lineTo(left + tile * 2, top - tile * 0.35)
        ..lineTo(left + tile * 4 + 8, top + tile * 0.5)
        ..close(),
      _paint,
    );
    _paint.color = const ui.Color(0xFF4E342E);
    canvas.drawRect(ui.Rect.fromLTWH(left + tile * 1.6, top + tile * 1.1, tile * 0.8, tile * 0.9), _paint);
    _paint.color = const ui.Color(0xFFFFF3C4);
    canvas.drawRect(ui.Rect.fromLTWH(left + tile * 0.3, top + tile * 0.85, tile * 0.8, tile * 0.6), _paint);
    canvas.drawRect(ui.Rect.fromLTWH(left + tile * 2.9, top + tile * 0.85, tile * 0.8, tile * 0.6), _paint);
    _label(canvas, 'SHOP', ui.Offset(left + tile * 2, top + tile * 0.1), 15, const ui.Color(0xFFFFFFFF));
  }

  // --- Dynamic things ----------------------------------------------------

  void _drawFallingStones(ui.Canvas canvas) {
    for (final f in sim.falling) {
      _blit(canvas, game.stoneImage, ui.Rect.fromLTWH(f.x * tile, f.y * tile, tile, tile));
    }
  }

  void _drawRobot(ui.Canvas canvas) {
    final cx = (sim.drawX + 0.5) * tile;
    final cy = (sim.drawY + 0.5) * tile;

    if (sim.phase == Phase.dead) {
      final t = sim.time - sim.deathTime;
      if (t < 0.8) {
        final k = t / 0.8;
        _paint.color = ui.Color.fromARGB(((1 - k) * 220).round(), 255, 160, 0);
        canvas.drawCircle(ui.Offset(cx, cy), tile * (0.3 + k * 1.1), _paint);
        _paint.color = ui.Color.fromARGB(((1 - k) * 255).round(), 255, 235, 120);
        canvas.drawCircle(ui.Offset(cx, cy), tile * (0.15 + k * 0.6), _paint);
      }
      return;
    }

    canvas.save();
    canvas.translate(cx, cy);

    // Drill (drawn first so the body overlaps its base).
    if (sim.isMining) {
      final dx = sim.mineX! - sim.x;
      final dy = sim.mineY! - sim.y;
      canvas.save();
      canvas.rotate(math.atan2(dy.toDouble(), dx.toDouble()));
      final shake = math.sin(sim.time * 90) * 1.2;
      canvas.translate(0, shake);
      final cone = ui.Path()
        ..moveTo(tile * 0.22, -tile * 0.17)
        ..lineTo(tile * 0.78, 0)
        ..lineTo(tile * 0.22, tile * 0.17)
        ..close();
      _paint.color = const ui.Color(0xFFB0BEC5);
      canvas.drawPath(cone, _paint);
      _paint
        ..color = const ui.Color(0xFF607D8B)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2;
      final phase = (sim.time * 6) % 1;
      for (var i = 0; i < 3; i++) {
        final u = ((i + phase) / 3);
        final px = tile * (0.22 + 0.5 * u);
        final half = tile * 0.17 * (1 - u);
        canvas.drawLine(ui.Offset(px, -half), ui.Offset(px + 5, half), _paint);
      }
      _paint.style = ui.PaintingStyle.fill;
      canvas.restore();
    }

    if (sim.facing == Dir.left) canvas.scale(-1, 1);

    // Treads.
    _paint.color = const ui.Color(0xFF37474F);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
          ui.Rect.fromCenter(center: ui.Offset(0, tile * 0.32), width: tile * 0.74, height: tile * 0.22),
          const ui.Radius.circular(8)),
      _paint,
    );
    _paint.color = const ui.Color(0xFF90A4AE);
    for (var i = -1; i <= 1; i++) {
      canvas.drawCircle(ui.Offset(i * tile * 0.22, tile * 0.32), tile * 0.05, _paint);
    }
    // Body.
    _paint.color = const ui.Color(0xFFFFB300);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
          ui.Rect.fromCenter(center: ui.Offset(0, tile * 0.08), width: tile * 0.62, height: tile * 0.5),
          const ui.Radius.circular(9)),
      _paint,
    );
    // Visor.
    _paint.color = const ui.Color(0xFF263238);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(-tile * 0.06, -tile * 0.14, tile * 0.32, tile * 0.2), const ui.Radius.circular(5)),
      _paint,
    );
    _paint.color = const ui.Color(0xFF4DD0E1);
    canvas.drawCircle(ui.Offset(tile * 0.14, -tile * 0.04), tile * 0.045, _paint);
    // Antenna.
    _paint
      ..color = const ui.Color(0xFF455A64)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(ui.Offset(-tile * 0.15, -tile * 0.18), ui.Offset(-tile * 0.15, -tile * 0.36), _paint);
    _paint.style = ui.PaintingStyle.fill;
    _paint.color = sim.energy < sim.maxEnergy * 0.2 && sim.y > 0
        ? const ui.Color(0xFFFF5252)
        : const ui.Color(0xFF69F0AE);
    canvas.drawCircle(ui.Offset(-tile * 0.15, -tile * 0.38), 3, _paint);
    canvas.restore();
  }

  void _drawParticles(ui.Canvas canvas) {
    for (final p in _particles) {
      _paint.color = p.color.withValues(alpha: (p.life / 0.5).clamp(0.0, 1.0));
      canvas.drawRect(ui.Rect.fromLTWH(p.x - 2, p.y - 2, 4, 4), _paint);
    }
  }

  /// Underground it gets darker; a soft light follows the robot.
  void _drawLight(ui.Canvas canvas, ui.Rect r) {
    // Pitch dark as soon as you leave the surface, light again on return.
    final depth = sim.drawY;
    final under = depth.clamp(0.0, 1.0);
    if (under <= 0) return;
    final alpha = under * (0.7 + 0.12 * math.min(1.0, depth / 420));
    final centre = ui.Offset((sim.drawX + 0.5) * tile, (sim.drawY + 0.5) * tile);
    _paint.shader = RadialGradient(
      colors: [
        const ui.Color(0x00000000),
        ui.Color.fromRGBO(0, 0, 0, alpha * 0.6),
        ui.Color.fromRGBO(0, 0, 0, alpha),
      ],
      stops: const [0.25, 0.65, 1.0],
    ).createShader(ui.Rect.fromCircle(center: centre, radius: tile * 6.5));
    canvas.drawRect(r.inflate(tile), _paint);
    _paint.shader = null;
  }

  void _label(ui.Canvas canvas, String text, ui.Offset center, double size, ui.Color color) {
    final key = '$text|$size|${color.toARGB32()}';
    final tp = _text.putIfAbsent(key, () {
      return TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
    });
    tp.paint(canvas, center - ui.Offset(tp.width / 2, tp.height / 2));
  }
}
