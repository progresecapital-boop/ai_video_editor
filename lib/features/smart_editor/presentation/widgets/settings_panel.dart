import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/project_controller.dart';

class SettingsPanel extends ConsumerStatefulWidget {
  const SettingsPanel({super.key});

  @override
  ConsumerState<SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends ConsumerState<SettingsPanel> {
  final _nameController = TextEditingController();
  String? _selectedModel;
  String? _selectedQuality;

  @override
  void initState() {
    super.initState();
  }
  
  // Sync state when project changes
  @override
  void didChangeDependencies() {
      super.didChangeDependencies();
  }

  @override
  Widget build(BuildContext context) {
    final projectState = ref.watch(projectControllerProvider);
    final project = projectState.selectedProject;

    if (project == null) {
        return Container(
            width: 384,
            color: const Color(0xFF1E293B),
            child: const Center(child: Text('Select a project', style: TextStyle(color: Colors.white54))),
        );
    }
    
    // Pre-fill only if not dirty or if project id changed (simple naive check)
    // For proper form handling we might want a useEffect or key on the widget
    if (_nameController.text.isEmpty || _nameController.text != project.name) {
       // Ideally use a Key to reset state, but this works for simple cases if we don't type while switching
       // A better way: key: ValueKey(project.id) on the parent or widget
    }

    return Container(
      width: 350,
      color: const Color(0xFF1E293B),
      padding: const EdgeInsets.all(24),
      key: ValueKey(project.id), // Reset state when project changes
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune, color: Color(0xFFFF6B8B)),
              const SizedBox(width: 8),
              Text(
                'Project Settings',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _SettingsForm(project: project),
        ],
      ),
    );
  }
}

class _SettingsForm extends ConsumerStatefulWidget {
    final dynamic project; // Using dynamic to avoid deep import issues in snippet if not needed, but robustly: Project
    const _SettingsForm({required this.project});

    @override
    ConsumerState<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends ConsumerState<_SettingsForm> {
    late TextEditingController _nameController;
    late String _selectedModel;
    late String _selectedQuality;

    @override
    void initState() {
        super.initState();
        _nameController = TextEditingController(text: widget.project.name);
        _selectedModel = widget.project.modelName;
        _selectedQuality = widget.project.draftQuality;
    }

    @override
    void dispose() {
        _nameController.dispose();
        super.dispose();
    }

    @override
    Widget build(BuildContext context) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                _buildLabel('Project Name'),
                TextField(
                    controller: _nameController,
                    style: const TextStyle(color: Colors.white),
                    decoration: _inputDecoration(''),
                ),
                const SizedBox(height: 16),
                _buildLabel('AI Model'),
                _buildDropdown(
                    value: _selectedModel,
                    items: [
                        'gemini-3-pro-preview',
                        'gemini-3-flash-preview',
                        'gemini-2.5-pro',
                    ],
                    onChanged: (v) => setState(() => _selectedModel = v!),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 4.0),
                  child: Text('Higher models consume more tokens.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                ),
                const SizedBox(height: 16),
                _buildLabel('Draft Quality'),
                _buildDropdown(
                    value: _selectedQuality, // Should match 'draftQuality' values in Project
                    items: [
                        '1080p Full HD',
                        '4K Ultra HD',
                        '720p',
                        '720p (Fastest)' // Ensuring match with default
                    ],
                    onChanged: (v) => setState(() => _selectedQuality = v!),
                ),
                
                const SizedBox(height: 32),
                SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                        onPressed: () {
                           // Save changes
                           final updated = widget.project.copyWith(
                               name: _nameController.text,
                               modelName: _selectedModel,
                               draftQuality: _selectedQuality,
                           );
                           ref.read(projectControllerProvider.notifier).updateProjectSettings(updated);
                           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved!')));
                        },
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF1A1F2C),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Apply Changes', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                        onPressed: () => _confirmDelete(context, widget.project),
                        icon: const Icon(Icons.delete, color: Colors.redAccent),
                        label: const Text('Delete Project', style: TextStyle(color: Colors.redAccent)),
                        style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Colors.redAccent),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                    ),
                ),
            ],
        );
    }

  void _confirmDelete(BuildContext context, dynamic project) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A2639),
        title: const Text('Delete Project?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Are you sure you want to delete "${project.name}"? This action cannot be undone.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () {
               ref.read(projectControllerProvider.notifier).deleteProject(project.id);
               Navigator.pop(ctx);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }
    
    Widget _buildLabel(String text) {
        return Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(text, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w500)),
        );
    }
    
    InputDecoration _inputDecoration(String hint) {
        return InputDecoration(
            hintText: hint,
            filled: true,
            fillColor: const Color(0xFF2D3B55),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Colors.white10)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Colors.white10)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFFF6B8B))),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        );
    }

    Widget _buildDropdown({required String value, required List<String> items, required Function(String?) onChanged}) {
        // Ensure value exists in items
        if (!items.contains(value)) {
           items.add(value);
        }

        return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
                color: const Color(0xFF2D3B55),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white10),
            ),
            child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                    value: value,
                    dropdownColor: const Color(0xFF2D3B55),
                    icon: const Icon(Icons.expand_more, color: Colors.white54),
                    isExpanded: true,
                    style: const TextStyle(color: Colors.white),
                    items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
                    onChanged: onChanged,
                ),
            ),
        );
    }
}
