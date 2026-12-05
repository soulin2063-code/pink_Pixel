import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ThemeController extends StateNotifier<ThemeMode> {
  ThemeController() : super(ThemeMode.dark);

  void setMode(ThemeMode mode) => state = mode;

  void toggle(Brightness platformBrightness) {
    final effective = state == ThemeMode.system
        ? platformBrightness
        : (state == ThemeMode.dark ? Brightness.dark : Brightness.light);
    state = effective == Brightness.dark ? ThemeMode.light : ThemeMode.dark;
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeController, ThemeMode>((ref) => ThemeController());
