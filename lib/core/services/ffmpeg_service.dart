import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:ai_video_editor/features/smart_editor/domain/models.dart';

class FFmpegService {
  String? _cachedFfmpegPath;

  Future<String> get _ffmpegPath async {
    if (_cachedFfmpegPath != null) return _cachedFfmpegPath!;

    // 1. Check project assets/bin (for dev/windows run)
    final projectPath = Directory.current.path;
    final devPath = p.join(projectPath, 'assets', 'bin', 'ffmpeg.exe');
    if (await File(devPath).exists()) {
      _cachedFfmpegPath = devPath;
      print('Found FFmpeg (Dev): $devPath');
      return devPath;
    }

    // 2. Check current executable directory (for packaged app)
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final prodPath = p.join(exeDir, 'data', 'flutter_assets', 'assets', 'bin', 'ffmpeg.exe');
    if (await File(prodPath).exists()) {
      _cachedFfmpegPath = prodPath;
      print('Found FFmpeg (Prod): $prodPath');
      return prodPath;
    }

    // 3. Fallback to system PATH
    _cachedFfmpegPath = 'ffmpeg';
    print('FFmpeg not found in assets, falling back to system PATH');
    return 'ffmpeg';
  }

  Future<String?> processVideo({
    required String inputPath,
    required List<VideoSegment> segments,
    required String quality, // '1080p Full HD', '4K Ultra HD', '720p (Fastest)', 'Original'
    void Function(double)? onProgress,
    void Function(Process)? onProcessStarted,
  }) async {
    final dir = await getTemporaryDirectory();
    final outputPath = p.join(dir.path, 'output_${DateTime.now().millisecondsSinceEpoch}.mp4');

    final path = await _ffmpegPath;
    final hasAudio = await _hasAudioStream(path, inputPath);
    final duration = await _getVideoDuration(path, inputPath);

    int? scaleHeight;
    if (quality == '4K Ultra HD') scaleHeight = 2160;
    else if (quality == '1080p Full HD') scaleHeight = 1080;
    else if (quality == '720p (Fastest)' || quality == '720p') scaleHeight = 720;
    // 'Original' -> null

    final filterComplex = StringBuffer();
    
    if (segments.length == 1) {
        final seg = segments[0];
        String scaleFilter = scaleHeight != null ? ',scale=-2:$scaleHeight' : '';
        filterComplex.write('[0:v]trim=start=${seg.start}:end=${seg.end},setpts=PTS-STARTPTS$scaleFilter[outv]');
        
        if (hasAudio) {
            filterComplex.write(';[0:a]atrim=start=${seg.start}:end=${seg.end},asetpts=PTS-STARTPTS[outa]');
        }
    } else {
        // Multi-segment
        for (int i = 0; i < segments.length; i++) {
          final seg = segments[i];
          filterComplex.write('[0:v]trim=start=${seg.start}:end=${seg.end},setpts=PTS-STARTPTS[v$i];');
          if (hasAudio) {
            filterComplex.write('[0:a]atrim=start=${seg.start}:end=${seg.end},asetpts=PTS-STARTPTS[a$i];');
          }
        }

        // Concat Inputs
        for (int i = 0; i < segments.length; i++) {
            filterComplex.write('[v$i]');
            if (hasAudio) filterComplex.write('[a$i]');
        }
        
        if (hasAudio) {
           if (scaleHeight != null) {
              filterComplex.write('concat=n=${segments.length}:v=1:a=1[v_concat][outa];[v_concat]scale=-2:$scaleHeight[outv]');
           } else {
              filterComplex.write('concat=n=${segments.length}:v=1:a=1[outv][outa]');
           }
        } else {
           if (scaleHeight != null) {
              filterComplex.write('concat=n=${segments.length}:v=1:a=0[v_concat];[v_concat]scale=-2:$scaleHeight[outv]');
           } else {
              filterComplex.write('concat=n=${segments.length}:v=1:a=0[outv]');
           }
        }
    }

    List<String> qualityArgs = [];
    switch (quality) {
      case 'Original':
        qualityArgs = ['-c:v', 'libx264', '-crf', '18', '-preset', 'slow'];
        break;
      case '4K Ultra HD':
        qualityArgs = ['-c:v', 'libx264', '-crf', '18', '-preset', 'medium'];
        break;
      case '1080p Full HD':
        qualityArgs = ['-c:v', 'libx264', '-crf', '23', '-preset', 'fast'];
        break;
      default:
        qualityArgs = ['-c:v', 'libx264', '-crf', '28', '-preset', 'ultrafast'];
        break;
    }

    final args = [
      '-y',
      '-i', inputPath,
      '-filter_complex', filterComplex.toString(),
      '-map', '[outv]',
    ];

    if (hasAudio) {
       args.addAll(['-map', '[outa]']);
    }

    args.addAll(qualityArgs);
    args.add(outputPath);

    final process = await Process.start(path, args);
    if (onProcessStarted != null) onProcessStarted(process);

    final errorLog = StringBuffer();
    process.stderr.transform(systemEncoding.decoder).listen((data) {
        errorLog.write(data);
        final timeMatch = RegExp(r'time=(\d{2}):(\d{2}):(\d{2}.\d{2})').firstMatch(data);
        if (timeMatch != null && duration > 0) {
          final h = int.parse(timeMatch.group(1)!);
          final m = int.parse(timeMatch.group(2)!);
          final s = double.parse(timeMatch.group(3)!);
          final currentTime = h * 3600 + m * 60 + s;
          
          final progress = (currentTime / duration).clamp(0.0, 1.0);
          if (onProgress != null) onProgress(progress);
        }
    });

    final exitCode = await process.exitCode;
    if (exitCode == 0) {
      return outputPath;
    } else {
      print('FFmpeg Error Log:\n$errorLog');
      throw Exception('FFmpeg failed (Exit code $exitCode). Check terminal for details.');
    }
  }

  Future<File> compressVideo(File videoFile, {
      void Function(double)? onProgress,
      void Function(Process)? onProcessStarted,
  }) async {
    final dir = await getTemporaryDirectory();
    final outputPath = p.join(dir.path, 'compressed_${DateTime.now().millisecondsSinceEpoch}.mp4');
    final path = await _ffmpegPath;
    final duration = await _getVideoDuration(path, videoFile.path);

    final args = [
      '-y',
      '-i', videoFile.path,
      '-vf', 'scale=-2:480',
      '-c:v', 'libx264',
      '-crf', '28',
      '-preset', 'ultrafast',
      outputPath
    ];

    final process = await Process.start(path, args);
    if (onProcessStarted != null) onProcessStarted(process);

    final errorLog = StringBuffer();
    process.stderr.transform(systemEncoding.decoder).listen((data) {
        errorLog.write(data);
        final timeMatch = RegExp(r'time=(\d{2}):(\d{2}):(\d{2}.\d{2})').firstMatch(data);
        if (timeMatch != null && duration > 0) {
          final h = int.parse(timeMatch.group(1)!);
          final m = int.parse(timeMatch.group(2)!);
          final s = double.parse(timeMatch.group(3)!);
          final currentTime = h * 3600 + m * 60 + s;
          if (onProgress != null) onProgress((currentTime / duration).clamp(0.0, 1.0));
        }
    });

    final exitCode = await process.exitCode;
    if (exitCode == 0) {
      return File(outputPath);
    } else {
      print('FFmpeg Compression Error Log:\n$errorLog');
      throw Exception('Compression failed (Exit code $exitCode). Check terminal.');
    }
  }

  Future<double> _getVideoDuration(String ffmpegPath, String inputPath) async {
    try {
      final result = await Process.run(ffmpegPath, ['-i', inputPath]);
      final output = result.stderr.toString();
      final durationMatch = RegExp(r'Duration: (\d{2}):(\d{2}):(\d{2}.\d{2})').firstMatch(output);
      if (durationMatch != null) {
         final h = int.parse(durationMatch.group(1)!);
         final m = int.parse(durationMatch.group(2)!);
         final s = double.parse(durationMatch.group(3)!);
         return h * 3600 + m * 60 + s;
      }
      return 0.0;
    } catch (e) {
      print('Error getting duration: $e');
      return 0.0;
    }
  }

  Future<bool> _hasAudioStream(String ffmpegPath, String inputPath) async {
    try {
      final result = await Process.run(ffmpegPath, ['-i', inputPath]);
      final output = result.stderr.toString();
      return output.contains('Audio:');
    } catch (e) {
      print('Error checking audio stream: $e');
      return false; 
    }
  }
}
