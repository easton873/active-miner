import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../game/config.dart';
import '../game/miner_sim.dart';
import 'theme.dart';

/// Heads-up display: stats, toast messages and (optionally) touch controls.
class Hud extends StatelessWidget {
  const Hud({
    super.key,
    required this.sim,
    required this.showTouch,
    required this.onShop,
    required this.onMenu,
  });

  final MinerSim sim;
  final bool showTouch;
  final VoidCallback onShop;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Bottom layer, so every button and panel above it wins hit tests.
        if (showTouch) Positioned.fill(child: _TouchZones(sim: sim)),
        Positioned(
          left: 10,
          top: 10,
          child: _StatsPanel(sim: sim),
        ),
        Positioned(
          right: 10,
          top: 10,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (sim.onSurface && sim.phase == Phase.playing) ...[
                FilledButton.icon(
                  onPressed: onShop,
                  icon: const Icon(Icons.storefront),
                  label: const Text('Shop'),
                ),
                const SizedBox(width: 8),
              ],
              _RoundButton(icon: Icons.menu, onTap: onMenu),
            ],
          ),
        ),
        if (sim.canJumpUp)
          Positioned.fill(
            child: Align(
              alignment: const Alignment(0, -0.35),
              child: FilledButton.icon(
                onPressed: sim.jumpToTop,
                icon: const Icon(Icons.vertical_align_top),
                label: const Text('Jump to top'),
              ),
            ),
          ),
        if (sim.canJumpDown)
          Positioned.fill(
            child: Align(
              alignment: const Alignment(0, 0.35),
              child: FilledButton.icon(
                onPressed: sim.jumpToBottom,
                icon: const Icon(Icons.vertical_align_bottom),
                label: const Text('Jump to bottom'),
              ),
            ),
          ),
        if (sim.message != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: showTouch ? 130 : 40,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: panelDecoration(radius: 20),
                child: Text(sim.message!),
              ),
            ),
          ),
        if (!showTouch)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Center(
              child: Text(
                'WASD / arrows: move & dig   Space: pillar   B: shop   Esc: menu',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ),
        if (showTouch) ...[
          Positioned(
            right: 20,
            bottom: 40,
            child: _HoldButton(
              size: 76,
              onDown: sim.togglePillar,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.vertical_align_center, size: 28),
                  Text('${sim.pillars}', style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({required this.sim});
  final MinerSim sim;

  @override
  Widget build(BuildContext context) {
    final energyFrac = (sim.energy / sim.maxEnergy).clamp(0.0, 1.0);
    final packFrac = (sim.inventoryCount / sim.backpackCap).clamp(0.0, 1.0);
    return Container(
      width: 190,
      padding: const EdgeInsets.all(10),
      decoration: panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.attach_money, color: kAmber, size: 20),
              Text(_fmt(sim.money),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const Spacer(),
              if (sim.prestige > 0)
                Tooltip(
                  message: 'Reboot level ${sim.prestige}',
                  child: Text('R${sim.prestige}',
                      style: const TextStyle(color: Colors.cyanAccent, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text('Depth ${sim.depth} m   (best ${sim.deepest})',
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const SizedBox(height: 8),
          _Bar(
            icon: Icons.bolt,
            fraction: energyFrac,
            color: Color.lerp(Colors.redAccent, Colors.greenAccent, energyFrac)!,
            label: '${sim.energy.round()}/${sim.maxEnergy.round()}',
          ),
          const SizedBox(height: 6),
          _Bar(
            icon: Icons.backpack,
            fraction: packFrac,
            color: sim.backpackFull ? Colors.redAccent : Colors.lightBlueAccent,
            label: sim.backpackFull
                ? 'FULL'
                : '${sim.inventoryCount}/${sim.backpackCap}',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Chip(icon: Icons.stairs, text: '${sim.ladders}'),
              _Chip(icon: Icons.vertical_align_center, text: '${sim.pillars}'),
              _Chip(icon: Icons.broken_image, text: '${sim.destroyers}'),
              if (sim.inventoryValue > 0)
                Text('~\$${_fmt(sim.inventoryValue)}',
                    style: const TextStyle(color: kAmber, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }
}

String _fmt(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

class _Bar extends StatelessWidget {
  const _Bar({required this.icon, required this.fraction, required this.color, required this.label});
  final IconData icon;
  final double fraction;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Stack(
              alignment: Alignment.center,
              children: [
                LinearProgressIndicator(
                  value: fraction,
                  minHeight: 16,
                  color: color,
                  backgroundColor: Colors.white12,
                ),
                Text(label,
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.white70),
          const SizedBox(width: 3),
          Text(text, style: const TextStyle(fontSize: 13)),
        ],
      );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: kPanel,
        shape: const CircleBorder(side: BorderSide(color: Colors.white12)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon)),
        ),
      );
}

/// Press-and-hold touch button built on raw pointer events so several can be
/// pressed at once and there is no tap delay.
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    required this.child,
    this.onDown,
    this.size = 64,
  });
  final Widget child;
  final VoidCallback? onDown;
  final double size;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  bool _down = false;

  void _set(bool v) {
    if (_down == v) return;
    setState(() => _down = v);
    if (v) widget.onDown?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 60),
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _down ? kAmber.withValues(alpha: 0.75) : kPanel,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24, width: 1.5),
        ),
        child: IconTheme(
          data: IconThemeData(color: _down ? Colors.black : Colors.white),
          child: DefaultTextStyle(
            style: TextStyle(color: _down ? Colors.black : Colors.white),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Touch steering: tap or hold near the top / bottom / left / right edge of the
/// screen to move that way. The middle of the screen and the area around the
/// pillar button do nothing.
class _TouchZones extends StatefulWidget {
  const _TouchZones({required this.sim});
  final MinerSim sim;

  @override
  State<_TouchZones> createState() => _TouchZonesState();
}

class _TouchZonesState extends State<_TouchZones> {
  /// Fraction of each screen dimension that counts as an edge zone.
  static const double band = 0.28;

  // Pillar button geometry (see Hud) plus a dead margin around it.
  static const double _pillarRight = 20, _pillarBottom = 40, _pillarSize = 76;
  static const double _pillarMargin = 28;

  final Map<int, Dir> _active = {};
  Size _size = Size.zero;

  Dir? _zoneAt(Offset p) {
    final w = _size.width, h = _size.height;
    if (w <= 0 || h <= 0) return null;
    final pillar = Rect.fromLTWH(
      w - _pillarRight - _pillarSize,
      h - _pillarBottom - _pillarSize,
      _pillarSize,
      _pillarSize,
    ).inflate(_pillarMargin);
    if (pillar.contains(p)) return null;

    // Distance into each edge band, 0 at the screen edge and 1 at the band's
    // inner border. Corners go to whichever edge the touch is closer to.
    final dx = math.min(p.dx, w - p.dx) / (w * band);
    final dy = math.min(p.dy, h - p.dy) / (h * band);
    if (dx >= 1 && dy >= 1) return null;
    if (dy < dx) return p.dy < h / 2 ? Dir.up : Dir.down;
    return p.dx < w / 2 ? Dir.left : Dir.right;
  }

  void _setPointer(int id, Dir? d) {
    final old = _active[id];
    if (old == d) return;
    if (d == null) {
      _active.remove(id);
    } else {
      _active[id] = d;
    }
    if (old != null && !_active.containsValue(old)) widget.sim.releaseDir(old);
    if (d != null) widget.sim.pressDir(d);
  }

  @override
  void dispose() {
    for (final d in _active.values.toSet()) {
      widget.sim.releaseDir(d);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      _size = c.biggest;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _setPointer(e.pointer, _zoneAt(e.localPosition)),
        onPointerMove: (e) => _setPointer(e.pointer, _zoneAt(e.localPosition)),
        onPointerUp: (e) => _setPointer(e.pointer, null),
        onPointerCancel: (e) => _setPointer(e.pointer, null),
        child: IgnorePointer(
          child: Stack(
            children: [
              if (widget.sim.onSurface) ...const [
              Align(alignment: Alignment(0, -0.97), child: _Hint(Icons.keyboard_arrow_up)),
              Align(alignment: Alignment(0, 0.97), child: _Hint(Icons.keyboard_arrow_down)),
              Align(alignment: Alignment(-0.98, 0), child: _Hint(Icons.keyboard_arrow_left)),
              Align(alignment: Alignment(0.98, 0), child: _Hint(Icons.keyboard_arrow_right)),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: 40, color: Colors.white.withValues(alpha: 0.28));
}
