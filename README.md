# Active Miner

Flutter + Flame port of the libGDX game *RoboMiner / ActiveMiner*. Dig down, collect gems, sell them,
upgrade your robot, and avoid falling stones.

Targets: **web** (WASD / arrow keys) and **iOS** (on-screen D-pad).

## Run

```sh
flutter pub get
flutter run -d chrome        # web
flutter run -d <ios device>  # iOS
flutter test                 # simulation tests
```

## Controls

| Action | Keyboard | Touch |
| --- | --- | --- |
| Move / dig / climb | WASD or arrows | D-pad |
| Place or pick up pillar | Space / E | Pillar button |
| Shop (on surface) | B | Shop button |
| Menu | Esc | Menu button |

## Layout

- `lib/game/` - rules and rendering. `miner_sim.dart` is pure Dart (no widgets) and unit tested;
  `miner_game.dart` is the Flame renderer; `config.dart` holds all tuning numbers and upgrade costs.
- `lib/ui/` - Flutter HUD, shop, menu and death overlays.
- `lib/persistence/` - save/load (shared_preferences).
