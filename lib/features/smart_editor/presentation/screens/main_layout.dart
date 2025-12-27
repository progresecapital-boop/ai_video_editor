import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/widgets/sidebar.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/widgets/chat_interface.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/widgets/settings_panel.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/settings_controller.dart';

class MainLayout extends ConsumerWidget {
  const MainLayout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Sidebar(),
          Expanded(child: ChatInterface()),
          _SettingsContainer(),
        ],
      ),
    );
  }
}

class _SettingsContainer extends ConsumerWidget {
  const _SettingsContainer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isVisible = ref.watch(settingsVisibilityProvider);
    if (!isVisible) return const SizedBox.shrink();
    return const SettingsPanel();
  }
}
