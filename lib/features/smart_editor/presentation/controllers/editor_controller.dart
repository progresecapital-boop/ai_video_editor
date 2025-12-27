import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ai_video_editor/core/services/gemini_service.dart';
import 'package:ai_video_editor/core/services/ffmpeg_service.dart';
import 'package:ai_video_editor/features/smart_editor/domain/models.dart';

// State definition
enum EditorStatus { idle, picking, analyzing, processing, completed, error }

class EditorState {
  final EditorStatus status;
  final File? originalVideo;
  final String? resultVideoPath;
  final List<VideoSegment> segments;
  final String? errorMessage;
  final String selectedModel;
  final List<String> processingSteps;
  final int currentStepIndex;
  final double uploadProgress;

  EditorState({
    this.status = EditorStatus.idle,
    this.originalVideo,
    this.resultVideoPath,
    this.segments = const [],
    this.errorMessage,
    this.selectedModel = 'gemini-3-flash-preview',
    this.processingSteps = const [
      'Comprimiendo video',
      'Subiendo video',
      'Analizando con IA',
      'Generando video Final'
    ],
    this.currentStepIndex = 0,
    this.uploadProgress = 0.0,
  });

  EditorState copyWith({
    EditorStatus? status,
    File? originalVideo,
    String? resultVideoPath,
    List<VideoSegment>? segments,
    String? errorMessage,
    String? selectedModel,
    int? currentStepIndex,
    double? uploadProgress,
    List<String>? processingSteps,
  }) {
    return EditorState(
      status: status ?? this.status,
      originalVideo: originalVideo ?? this.originalVideo,
      resultVideoPath: resultVideoPath ?? this.resultVideoPath,
      segments: segments ?? this.segments,
      errorMessage: errorMessage ?? this.errorMessage,
      selectedModel: selectedModel ?? this.selectedModel,
      currentStepIndex: currentStepIndex ?? this.currentStepIndex,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      processingSteps: processingSteps ?? this.processingSteps,
    );
  }
}

// Controller
class EditorController extends Notifier<EditorState> {
  late final GeminiService _geminiService;
  late final FFmpegService _ffmpegService;
  Process? _activeProcess;
  bool _isCancelled = false;

  @override
  EditorState build() {
    _geminiService = ref.read(geminiServiceProvider);
    _ffmpegService = ref.read(ffmpegServiceProvider);
    return EditorState();
  }

  Future<void> pickVideo() async {
    try {
      state = state.copyWith(status: EditorStatus.picking);
      final picker = ImagePicker();
      final pickedFile = await picker.pickVideo(source: ImageSource.gallery);

      if (pickedFile != null) {
        state = state.copyWith(
          status: EditorStatus.idle,
          originalVideo: File(pickedFile.path),
          errorMessage: null,
        );
      } else {
        state = state.copyWith(status: EditorStatus.idle);
      }
    } catch (e) {
      state = state.copyWith(status: EditorStatus.error, errorMessage: e.toString());
    }
  }

  void cancelProcessing() {
    _isCancelled = true;
    _activeProcess?.kill();
    _activeProcess = null;
    state = state.copyWith(
       status: EditorStatus.idle,
       errorMessage: 'Process cancelled by user',
    );
  }

  Future<void> processOriginalQuality(File originalVideo, List<VideoSegment> segments) async {
       if (segments.isEmpty) return;
       try {
           _isCancelled = false;
           state = state.copyWith(
              status: EditorStatus.processing,
              errorMessage: null,
              processingSteps: ['Generating Original Quality'],
              currentStepIndex: 0,
              uploadProgress: 0.0,
           );

           final outputPath = await _ffmpegService.processVideo(
             inputPath: originalVideo.path,
             segments: segments,
             quality: 'Original',
             onProgress: (p) => state = state.copyWith(uploadProgress: p),
             onProcessStarted: (p) => _activeProcess = p,
           );

           if (_isCancelled) return;

           state = state.copyWith(
             status: EditorStatus.completed,
             resultVideoPath: outputPath,
           );
       } catch (e) {
           if (!_isCancelled) {
              state = state.copyWith(status: EditorStatus.error, errorMessage: e.toString());
           }
       }
  }

  Future<void> processVideo(String instruction) async {
    if (state.originalVideo == null) return;
    _isCancelled = false;

    try {
      state = state.copyWith(
        status: EditorStatus.analyzing, 
        errorMessage: null,
        currentStepIndex: 0,
        uploadProgress: 0.0,
        processingSteps: [
            'Comprimiendo video',
            'Subiendo video',
            'Analizando con IA',
            'Generando video Final'
        ]
      );
      
      File videoToAnalyze = state.originalVideo!;
      String apiKey = const String.fromEnvironment('GEMINI_API_KEY');
      
      if (apiKey.isEmpty) {
        throw Exception('API Key no encontrada. Por favor, lanza la app con --dart-define=GEMINI_API_KEY=tu_clave');
      }
      
      
      if (_isCancelled) return;

      final fileSize = await videoToAnalyze.length();
      // Compression Step (Step 0)
      if (fileSize > 200 * 1024 * 1024) { 
         if (_isCancelled) return;
         videoToAnalyze = await _ffmpegService.compressVideo(
           state.originalVideo!,
           onProgress: (progress) {
             if (!_isCancelled) state = state.copyWith(uploadProgress: progress);
           },
           onProcessStarted: (p) => _activeProcess = p,
         );
      }
      
      if (_isCancelled) return;

      // Upload Step (Step 1)
      state = state.copyWith(currentStepIndex: 1, uploadProgress: 0.0);
      String? fileUri; 
      try {
        fileUri = await _geminiService.uploadFile(
          videoToAnalyze, 
          apiKey,
          (progress) {
             if (!_isCancelled && progress < 1.0) {
                 final displayProgress = progress >= 1.0 ? 0.99 : progress;
                 state = state.copyWith(uploadProgress: displayProgress);
             }
          }
        );

        if (_isCancelled) return;
        
        // Analyzing Step (Step 2)
        state = state.copyWith(currentStepIndex: 2, uploadProgress: 0.0);
        
        bool analyzing = true;
        _simulateAnalysisProgress(() => analyzing && !_isCancelled);
        
        List<VideoSegment> segments = [];
        try {
          await _geminiService.waitForFileActive(fileUri, apiKey);
          if (_isCancelled) return;
          
          segments = await _geminiService.generateContentFromVideo(
            fileUri: fileUri, 
            instruction: instruction, 
            apiKey: apiKey,
            modelName: state.selectedModel
          );
          
          if (_isCancelled) return;
          
          print("Gemini found segments: ${segments.length}");
          state = state.copyWith(segments: segments);
        } finally {
          analyzing = false;
        }
        
        if (_isCancelled) return;

        // Final Processing (Step 3)
        if (state.segments.isNotEmpty) {
          state = state.copyWith(
            status: EditorStatus.processing,
            currentStepIndex: 3,
            uploadProgress: 0.0,
          );
          
          final outputPath = await _ffmpegService.processVideo(
            inputPath: state.originalVideo!.path,
            segments: state.segments,
            quality: '720p (Fastest)',
            onProgress: (progress) {
               if (!_isCancelled) state = state.copyWith(uploadProgress: progress);
            },
            onProcessStarted: (p) => _activeProcess = p,
          );
          
          if (_isCancelled) return;
          
          state = state.copyWith(
            status: EditorStatus.completed,
            resultVideoPath: outputPath,
          );
        } else {
           state = state.copyWith(status: EditorStatus.error, errorMessage: "No segments found.");
        }
      } catch (e) {
          if (!_isCancelled) state = state.copyWith(status: EditorStatus.error, errorMessage: e.toString());
      }
    } catch (e) {
      if (!_isCancelled) state = state.copyWith(status: EditorStatus.error, errorMessage: e.toString());
    }
  }

  Future<void> _simulateAnalysisProgress(bool Function() check) async {
      double p = 0.0;
      while (check() && p < 0.9) {
          await Future.delayed(const Duration(milliseconds: 500));
          if (!check()) break;
          p += 0.05;
          state = state.copyWith(uploadProgress: p);
      }
  }
}

// Providers
final geminiServiceProvider = Provider((ref) => GeminiService());
final ffmpegServiceProvider = Provider((ref) => FFmpegService());

final editorControllerProvider = NotifierProvider<EditorController, EditorState>(EditorController.new);
