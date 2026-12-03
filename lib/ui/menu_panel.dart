import 'package:flutter/material.dart';

import '../game/miner_sim.dart';
import 'theme.dart';

class MenuPanel extends StatefulWidget {
  const MenuPanel({
    super.key,
    required this.sim,
    required this.touchControls,
    required this.onToggleTouch,
    required this.onClose,
  });

  final MinerSim sim;
  final bool touchControls;
  final ValueChanged<bool> onToggleTouch;
  final VoidCallback onClose;

  @override
  State<MenuPanel> createState() => _MenuPanelState();
}

class _MenuPanelState extends State<MenuPanel> {
  bool _confirmReset = false;
  bool _confirmDestruct = false;
  bool _saved = false;

  @override
  Widget build(BuildContext context) {
    final sim = widget.sim;
    return GestureDetector(
      onTap: widget.onClose,
      child: Container(
        color: Colors.black54,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: GestureDetector(
          onTap: () {},
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.all(20),
            decoration: panelDecoration(color: kPanelSolid, radius: 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Paused', style: Theme.of(context).textTheme.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  FilledButton(onPressed: widget.onClose, child: const Text('Resume')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () {
                      sim.save();
                      setState(() => _saved = true);
                    },
                    child: Text(_saved ? 'Saved ✓' : 'Save now'),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('On-screen controls'),
                    value: widget.touchControls,
                    onChanged: widget.onToggleTouch,
                  ),
                  const Divider(),
                  const Text(
                    'Controls\n'
                    'WASD / arrows: move, dig and climb\n'
                    'Space or E: place / pick up a pillar\n'
                    'B: shop (on the surface)   Esc: menu\n'
                    'Touch: tap or hold the top, bottom, left or right of the screen\n\n'
                    'Tips\n'
                    '• Mining a block frees any stone above it. Loose stones wobble, then fall.\n'
                    '• Pillars stop stones falling into your tunnel.\n'
                    '• Stones need a stone destroyer to mine; each one is used up.\n'
                    '• Tap a direction to keep digging until the block breaks, tap again to step in. Hold to keep going.\n'
                    '• Climbing uses a ladder per step. Out of battery? You lose half your ore.',
                    style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
                  ),
                  const Divider(),
                  if (!sim.onSurface)
                    TextButton(
                      onPressed: () {
                        if (_confirmDestruct) {
                          widget.onClose();
                          sim.selfDestruct();
                        } else {
                          setState(() => _confirmDestruct = true);
                        }
                      },
                      child: Text(
                        _confirmDestruct ? 'Tap again: lose ore & return to surface' : 'Self-destruct (stuck?)',
                        style: const TextStyle(color: Colors.orangeAccent),
                      ),
                    ),
                  TextButton(
                    onPressed: () {
                      if (_confirmReset) {
                        widget.onClose();
                        sim.newGame();
                      } else {
                        setState(() => _confirmReset = true);
                      }
                    },
                    child: Text(
                      _confirmReset ? 'Tap again: erase everything' : 'New game',
                      style: const TextStyle(color: Colors.redAccent),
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
