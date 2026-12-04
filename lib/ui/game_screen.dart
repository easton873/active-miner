import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/config.dart';
import '../game/miner_game.dart';
import '../game/miner_sim.dart';
import 'hud.dart';
import 'menu_panel.dart';
import 'shop_panel.dart';
import 'theme.dart';

enum _Overlay { none, shop, menu }

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.sim});
  final MinerSim sim;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late final MinerGame _game = MinerGame(widget.sim);
  final FocusNode _focus = FocusNode();
  _Overlay _overlay = _Overlay.none;
  bool? _touchOverride;

  MinerSim get sim => widget.sim;

  static final _keyDirs = <LogicalKeyboardKey, Dir>{
    LogicalKeyboardKey.keyW: Dir.up,
    LogicalKeyboardKey.arrowUp: Dir.up,
    LogicalKeyboardKey.keyA: Dir.left,
    LogicalKeyboardKey.arrowLeft: Dir.left,
    LogicalKeyboardKey.keyS: Dir.down,
    LogicalKeyboardKey.arrowDown: Dir.down,
    LogicalKeyboardKey.keyD: Dir.right,
    LogicalKeyboardKey.arrowRight: Dir.right,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      sim.releaseAll();
      if (sim.onSurface) sim.save(); // only the surface saves
    }
  }

  void _setOverlay(_Overlay o) {
    setState(() => _overlay = o);
    sim.paused = o != _Overlay.none;
    sim.releaseAll();
    if (o == _Overlay.none) _focus.requestFocus();
    sim.refresh();
  }

  void _toggleShop() {
    if (_overlay == _Overlay.shop) {
      _setOverlay(_Overlay.none);
    } else if (sim.onSurface && _overlay == _Overlay.none) {
      _setOverlay(_Overlay.shop);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyRepeatEvent) return KeyEventResult.handled;
    final down = e is KeyDownEvent;
    final dir = _keyDirs[e.logicalKey];

    if (dir != null) {
      if (_overlay != _Overlay.none) return KeyEventResult.handled;
      down ? sim.pressDir(dir) : sim.releaseDir(dir);
      return KeyEventResult.handled;
    }
    if (!down) return KeyEventResult.ignored;

    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyE) {
      sim.togglePillar();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyB || k == LogicalKeyboardKey.keyT) {
      _toggleShop();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyP) {
      _setOverlay(_overlay == _Overlay.none ? _Overlay.menu : _Overlay.none);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.enter && sim.phase == Phase.dead) {
      sim.respawn();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _showTouch(BuildContext context) {
    if (_touchOverride != null) return _touchOverride!;
    final mobile = defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    return mobile || MediaQuery.sizeOf(context).shortestSide < 600;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _focus.requestFocus(),
              child: GameWidget(game: _game),
            ),
            SafeArea(
              child: ListenableBuilder(
                listenable: sim,
                builder: (context, _) => Hud(
                  sim: sim,
                  showTouch: _showTouch(context),
                  onShop: _toggleShop,
                  onMenu: () => _setOverlay(_Overlay.menu),
                ),
              ),
            ),
            if (_overlay == _Overlay.shop)
              ShopPanel(sim: sim, onClose: () => _setOverlay(_Overlay.none)),
            if (_overlay == _Overlay.menu)
              MenuPanel(
                sim: sim,
                touchControls: _showTouch(context),
                onToggleTouch: (v) => setState(() => _touchOverride = v),
                onClose: () => _setOverlay(_Overlay.none),
              ),
            ListenableBuilder(
              listenable: sim,
              builder: (context, _) =>
                  sim.phase == Phase.dead ? _DeathPanel(sim: sim, onRespawn: () {
                    sim.respawn();
                    _focus.requestFocus();
                  }) : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeathPanel extends StatelessWidget {
  const _DeathPanel({required this.sim, required this.onRespawn});
  final MinerSim sim;
  final VoidCallback onRespawn;

  @override
  Widget build(BuildContext context) {
    final cause = sim.deathCause;
    final (title, body) = switch (cause) {
      DeathCause.crushed => ('Crushed!', 'A falling stone flattened your robot.'),
      DeathCause.fall => ('Too far to fall', 'Your shock absorbers could not take it.'),
      DeathCause.battery => ('Battery dead', 'Your robot was towed home, losing all its ore.'),
      DeathCause.selfDestruct => ('Self-destructed', 'A fresh robot is ready on the surface.'),
      null => ('', ''),
    };
    return Container(
      color: Colors.black54,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380),
        padding: const EdgeInsets.all(24),
        decoration: panelDecoration(color: kPanelSolid),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(body, textAlign: TextAlign.center),
            if (sim.oreLost > 0) ...[
              const SizedBox(height: 8),
              Text('Ore lost: ${sim.oreLost}',
                  style: const TextStyle(color: Colors.redAccent)),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: onRespawn, child: const Text('Back to the surface')),
          ],
        ),
      ),
    );
  }
}
