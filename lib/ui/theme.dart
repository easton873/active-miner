import 'package:flutter/material.dart';

const Color kAmber = Color(0xFFFFB300);
const Color kPanel = Color(0xE61B1512);
const Color kPanelSolid = Color(0xFF1B1512);
const Color kPanelLight = Color(0xFF2A211C);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kAmber,
    brightness: Brightness.dark,
  ).copyWith(surface: kPanelSolid, primary: kAmber, onPrimary: Colors.black);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: const Color(0xFF120D0A),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );
}

BoxDecoration panelDecoration({double radius = 16, Color color = kPanel}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Colors.white12),
    );
