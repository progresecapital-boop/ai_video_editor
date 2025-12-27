import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ai_video_editor/core/database/video_database.dart';
import 'package:ai_video_editor/features/smart_editor/domain/models.dart';
import 'package:ai_video_editor/core/services/gemini_service.dart';
import 'package:ai_video_editor/core/services/ffmpeg_service.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/editor_controller.dart';
import 'package:ai_video_editor/features/smart_editor/presentation/controllers/project_controller.dart';

class ChatState {
  final int? projectId;
  final List<ChatMessage> messages;
  final bool isProcessing;
  final String? error;
  final double currentProgress; 
  final String statusMessage;
  final bool isCompressingAttachment;
  final double attachmentCompressionProgress;
  final String? compressedAttachmentPath;

  ChatState({
    this.projectId,
    this.messages = const [],
    this.isProcessing = false,
    this.error,
    this.currentProgress = 0.0,
    this.statusMessage = '',
    this.isCompressingAttachment = false,
    this.attachmentCompressionProgress = 0.0,
    this.compressedAttachmentPath,
  });

  ChatState copyWith({
    int? projectId,
    List<ChatMessage>? messages,
    bool? isProcessing,
    String? error,
    double? currentProgress,
    String? statusMessage,
    bool? isCompressingAttachment,
    double? attachmentCompressionProgress,
    String? compressedAttachmentPath,
  }) {
    return ChatState(
      projectId: projectId ?? this.projectId,
      messages: messages ?? this.messages,
      isProcessing: isProcessing ?? this.isProcessing,
      error: error,
      currentProgress: currentProgress ?? this.currentProgress,
      statusMessage: statusMessage ?? this.statusMessage,
      isCompressingAttachment: isCompressingAttachment ?? this.isCompressingAttachment,
      attachmentCompressionProgress: attachmentCompressionProgress ?? this.attachmentCompressionProgress,
      compressedAttachmentPath: compressedAttachmentPath ?? this.compressedAttachmentPath,
    );
  }
}

class ChatController extends Notifier<ChatState> {
  late final VideoDatabase _db;
  late final GeminiService _geminiService;
  late final FFmpegService _ffmpegService;

  bool _isCancelled = false;
  Process? _activeProcess;
  Process? _compressionProcess;
  File? _currentOriginalFile;
  Future<File>? _compressionTask;

  @override
  ChatState build() {
    _db = VideoDatabase.instance;
    _geminiService = ref.read(geminiServiceProvider);
    _ffmpegService = ref.read(ffmpegServiceProvider);
    
    final project = ref.read(projectControllerProvider).selectedProject;
    if (project != null && project.id != state.projectId) {
       Future.microtask(() => loadChat(project.id!));
    }

    ref.listen(projectControllerProvider, (previous, next) {
      if (next.selectedProject?.id != previous?.selectedProject?.id && next.selectedProject != null) {
         loadChat(next.selectedProject!.id!);
      }
    });
    
    return ChatState();
  }

  void cancelProcessing() {
    _isCancelled = true;
    _activeProcess?.kill();
    _activeProcess = null;
    cancelCompression();
    state = state.copyWith(
      isProcessing: false,
      statusMessage: 'Proceso cancelado',
      currentProgress: 0.0,
    );
  }

  Future<void> preCompressAttachment(File file) async {
    _currentOriginalFile = file;
    _compressionTask = null;
    
    final fileSize = await file.length();
    // Only compress if > 200MB
    if (fileSize <= 200 * 1024 * 1024) {
      state = state.copyWith(
        compressedAttachmentPath: file.path,
        isCompressingAttachment: false,
        attachmentCompressionProgress: 1.0,
      );
      return;
    }

    state = state.copyWith(
      isCompressingAttachment: true,
      attachmentCompressionProgress: 0.0,
      compressedAttachmentPath: null,
    );

    _compressionTask = _ffmpegService.compressVideo(
      file,
      onProgress: (p) {
        state = state.copyWith(attachmentCompressionProgress: p);
      },
      onProcessStarted: (p) => _compressionProcess = p,
    );

    try {
      final compressedFile = await _compressionTask;
      state = state.copyWith(
        isCompressingAttachment: false,
        compressedAttachmentPath: compressedFile!.path,
        attachmentCompressionProgress: 1.0,
      );
    } catch (e) {
      if (!_isCancelled) {
        state = state.copyWith(
          isCompressingAttachment: false,
          error: "Error al comprimir adjunto: $e",
        );
      }
    } finally {
      _compressionProcess = null;
    }
  }

  void cancelCompression() {
    _compressionProcess?.kill();
    _compressionProcess = null;
    _compressionTask = null;
    
    // Clean up temp file if exists
    if (state.compressedAttachmentPath != null && state.compressedAttachmentPath != _currentOriginalFile?.path) {
      final file = File(state.compressedAttachmentPath!);
      if (file.existsSync()) {
        try { file.deleteSync(); } catch (_) {}
      }
    }

    state = state.copyWith(
      isCompressingAttachment: false,
      attachmentCompressionProgress: 0.0,
      compressedAttachmentPath: null,
    );
    _currentOriginalFile = null;
  }

  Future<void> loadChat(int projectId) async {
    try {
      final messages = await _db.readMessages(projectId);
      state = ChatState(projectId: projectId, messages: messages);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> sendMessage(String text, {File? attachedVideo}) async {
    if (state.projectId == null) return;
    final projectId = state.projectId!;
    _isCancelled = false;
    
    final userMsg = ChatMessage(
        projectId: projectId, 
        isUser: true, 
        content: text,
        videoPath: attachedVideo?.path
    );
    
    try {
      state = state.copyWith(isProcessing: true, error: null, currentProgress: 0.05, statusMessage: 'Guardando mensaje...');
      final savedUserMsg = await _db.createMessage(userMsg);
      state = state.copyWith(
          messages: [...state.messages, savedUserMsg],
          currentProgress: 0.1
      );

      Project project = await _db.readProject(projectId);
      File? sourceVideoFile;

      if (attachedVideo != null) {
        if (project.sourceVideoPath == null) {
          project = project.copyWith(sourceVideoPath: attachedVideo.path);
          await _db.updateProject(project);
          ref.read(projectControllerProvider.notifier).updateProjectSettings(project);
        }
        sourceVideoFile = attachedVideo;
      } else if (project.sourceVideoPath != null) {
        sourceVideoFile = File(project.sourceVideoPath!);
      }

      if (sourceVideoFile == null) {
        await _addAiResponse(projectId, "Por favor, sube un video para comenzar a editar.");
        state = state.copyWith(isProcessing: false);
        return;
      }

      if (_isCancelled) return;

      String apiKey = const String.fromEnvironment('GEMINI_API_KEY');

      if (apiKey.isEmpty) {
        await _addAiResponse(projectId, "Error: API Key no configurada. Por favor, lanza la app con --dart-define=GEMINI_API_KEY=tu_clave");
        state = state.copyWith(isProcessing: false);
        return;
      }

      String? fileUri = project.geminiFileUri;
      File videoToAnalyze = sourceVideoFile;

      // If we have an attached video, use the compressed version (waiting if needed)
      if (attachedVideo != null) {
          if (state.isCompressingAttachment && _compressionTask != null) {
              state = state.copyWith(statusMessage: "Esperando a que termine la compresión...");
              videoToAnalyze = await _compressionTask!;
          } else if (state.compressedAttachmentPath != null) {
              videoToAnalyze = File(state.compressedAttachmentPath!);
          } else {
              // Fallback if compression failed or didn't start correctly for some reason
              videoToAnalyze = attachedVideo;
          }
      }

      // Only compress and upload if we don't already have a fileUri from Gemini
      if (fileUri == null) {
          // If we didn't already compress (as an attachment), check the project's source video
          if (attachedVideo == null) {
              final fileSize = await videoToAnalyze.length();
              if (fileSize > 200 * 1024 * 1024) { 
                  state = state.copyWith(statusMessage: 'Comprimiendo video...', currentProgress: 0.1);
                  videoToAnalyze = await _ffmpegService.compressVideo(
                      videoToAnalyze,
                      onProgress: (p) {
                          if (!_isCancelled) state = state.copyWith(currentProgress: 0.1 + (p * 0.2));
                      },
                      onProcessStarted: (p) => _activeProcess = p,
                  );
              }
          }

          if (_isCancelled) return;

          state = state.copyWith(statusMessage: 'Subiendo video...', currentProgress: 0.3);
          fileUri = await _geminiService.uploadFile(videoToAnalyze, apiKey, (p) {
              if (!_isCancelled) state = state.copyWith(currentProgress: 0.3 + (p * 0.3));
          });
          
          if (_isCancelled) return;
          
          project = project.copyWith(geminiFileUri: fileUri);
          await _db.updateProject(project);

          // After successful upload, we can clean up the compressed file if it was a temp one
          if (state.compressedAttachmentPath != null && state.compressedAttachmentPath != attachedVideo?.path) {
              cancelCompression();
          }
      }

      if (_isCancelled) return;

      state = state.copyWith(statusMessage: 'Analizando por la IA...', currentProgress: 0.6);
      await _geminiService.waitForFileActive(fileUri, apiKey);
      if (_isCancelled) return;

      final segments = await _geminiService.generateContentFromVideo(
        fileUri: fileUri,
        instruction: text,
        apiKey: apiKey,
        modelName: project.modelName,
        history: state.messages,
      );

      if (_isCancelled) return;

      if (segments.isNotEmpty) {
          state = state.copyWith(statusMessage: 'Edición de borrador...', currentProgress: 0.8);
          final outputPath = await _ffmpegService.processVideo(
              inputPath: sourceVideoFile.path,
              segments: segments,
              quality: project.draftQuality,
              onProgress: (p) {
                  if (!_isCancelled) state = state.copyWith(currentProgress: 0.8 + (p * 0.19));
              },
              onProcessStarted: (p) => _activeProcess = p,
          );
          
          if (_isCancelled) return;

          if (outputPath != null) {
             await _addAiResponse(
                 projectId, 
                 "He editado el video según tu instrucción: \"$text\"", 
                 videoPath: outputPath,
                 metadata: {'segments': segments.map((s) => s.toJson()).toList()}
             );
          } else {
             await _addAiResponse(projectId, "No pude generar el video.");
          }
      } else {
          await _addAiResponse(projectId, "No pude encontrar segmentos relevantes.");
      }

      state = state.copyWith(isProcessing: false, currentProgress: 1.0, statusMessage: 'Listo');

    } catch (e) {
      if (!_isCancelled) {
          state = state.copyWith(isProcessing: false, error: e.toString());
          await _addAiResponse(projectId, "Error: ${e.toString()}");
      }
    } finally {
        _activeProcess = null;
    }
  }

  Future<void> _addAiResponse(int projectId, String content, {String? videoPath, Map<String, dynamic>? metadata}) async {
      final aiMsg = ChatMessage(
          projectId: projectId,
          isUser: false,
          content: content,
          videoPath: videoPath,
          metadata: metadata
      );
      final savedMsg = await _db.createMessage(aiMsg);
      state = state.copyWith(messages: [...state.messages, savedMsg]);
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(ChatController.new);
