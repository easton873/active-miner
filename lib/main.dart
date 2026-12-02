import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'game/miner_sim.dart';
import 'game/save_data.dart';
import 'persistence/save_store.dart';
import 'ui/game_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SaveStore.open();
  final save = store.load() ?? SaveData(seed: math.Random().nextInt(1 << 30));
  final sim = MinerSim(save)..onSave = (d) => store.save(d);
  runApp(ActiveMinerApp(sim: sim));
}

class ActiveMinerApp extends StatelessWidget {
  const ActiveMinerApp({super.key, required this.sim});
  final MinerSim sim;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Active Miner',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: GameScreen(sim: sim),
    );
  }
}
