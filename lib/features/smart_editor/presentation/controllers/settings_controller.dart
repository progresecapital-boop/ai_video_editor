import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsVisibility extends Notifier<bool> {
  @override
  bool build() {
    return false;
  }

  void toggle() {
    state = !state;
  }
}

final settingsVisibilityProvider = NotifierProvider<SettingsVisibility, bool>(SettingsVisibility.new);
