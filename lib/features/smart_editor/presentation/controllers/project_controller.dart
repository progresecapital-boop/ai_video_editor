import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ai_video_editor/core/database/video_database.dart';
import 'package:ai_video_editor/features/smart_editor/domain/models.dart';

class ProjectState {
  final List<Project> projects;
  final Project? selectedProject;
  final bool isLoading;
  final String? error;

  ProjectState({
    this.projects = const [],
    this.selectedProject,
    this.isLoading = false,
    this.error,
  });

  ProjectState copyWith({
    List<Project>? projects,
    Project? selectedProject,
    bool? isLoading,
    String? error,
  }) {
    return ProjectState(
      projects: projects ?? this.projects,
      selectedProject: selectedProject ?? this.selectedProject,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class ProjectController extends Notifier<ProjectState> {
  late final VideoDatabase _db;

  @override
  ProjectState build() {
    _db = VideoDatabase.instance;
    _loadProjects();
    return ProjectState(isLoading: true);
  }

  Future<void> _loadProjects() async {
    try {
      final projects = await _db.readAllProjects();
      state = state.copyWith(projects: projects, isLoading: false);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
    }
  }

  Future<void> createProject(String name, String model, String quality) async {
    try {
      state = state.copyWith(isLoading: true);
      final newProject = Project(
        name: name,
        modelName: model,
        draftQuality: quality,
      );
      final created = await _db.createProject(newProject);
      await _loadProjects();
      selectProject(created.id!);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
    }
  }

  Future<void> selectProject(int id) async {
    try {
      final project = state.projects.firstWhere((p) => p.id == id);
      state = state.copyWith(selectedProject: project);
    } catch (e) {
       // Only if not in list, try fetching from DB directly or error
       try {
         final project = await _db.readProject(id);
         state = state.copyWith(selectedProject: project);
       } catch (e) {
         state = state.copyWith(error: "Project not found");
       }
    }
  }
  
  Future<void> updateProjectSettings(Project project) async {
      try {
          await _db.updateProject(project);
          // Update list to reflect changes (e.g. name change or settings)
          await _loadProjects(); 
          // Re-select if it was the selected one
          if (state.selectedProject?.id == project.id) {
              state = state.copyWith(selectedProject: project);
          }
      } catch (e) {
          state = state.copyWith(error: e.toString());
      }
  }
  Future<void> deleteProject(int id) async {
      try {
          state = state.copyWith(isLoading: true);
          
          // 1. Get all associated video files (drafts)
          final videoPaths = await _db.getProjectVideoPaths(id);
          
          final projectToDelete = state.projects.firstWhere((p) => p.id == id);
          final sourcePath = projectToDelete.sourceVideoPath;

          // 2. Delete files from disk
          for (final path in videoPaths) {
              if (path == sourcePath) continue; // DO NOT DELETE SOURCE VIDEO

              final file = File(path);
              if (await file.exists()) {
                  try {
                      await file.delete();
                  } catch (e) {
                      print("Error deleting file $path: $e");
                  }
              }
          }

          // Delete thumbnail if exists
          if (state.projects.firstWhere((p) => p.id == id).thumbnailPath != null) {
              final thumbPath = state.projects.firstWhere((p) => p.id == id).thumbnailPath!;
               final thumbFile = File(thumbPath);
               if (await thumbFile.exists()) {
                   try {
                       await thumbFile.delete();
                   } catch (e) { print("Error deleting thumbnail: $e"); }
               }
          }

          // 3. Delete from DB
          await _db.deleteProject(id);
          
          // 4. Reload and update state
          await _loadProjects();
          
          if (state.selectedProject?.id == id) {
              state = state.copyWith(selectedProject: null);
          } else {
             state = state.copyWith(isLoading: false);
          }
      } catch (e) {
          state = state.copyWith(error: e.toString(), isLoading: false);
      }
  }
}

final projectControllerProvider = NotifierProvider<ProjectController, ProjectState>(ProjectController.new);
