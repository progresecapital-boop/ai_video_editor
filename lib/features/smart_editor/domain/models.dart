import 'dart:convert';

class Project {
  final int? id;
  final String name;
  final String modelName;
  final String draftQuality;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? sourceVideoPath;
  final String? geminiFileUri;
  final String? thumbnailPath;

  Project({
    this.id,
    required this.name,
    this.modelName = 'gemini-2.5-pro',
    this.draftQuality = '720p',
    DateTime? createdAt,
    DateTime? updatedAt,
    this.thumbnailPath,
    this.sourceVideoPath,
    this.geminiFileUri,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Project copyWith({
    int? id,
    String? name,
    String? modelName,
    String? draftQuality,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? thumbnailPath,
    String? sourceVideoPath,
    String? geminiFileUri,
  }) {
    return Project(
      id: id ?? this.id,
      name: name ?? this.name,
      modelName: modelName ?? this.modelName,
      draftQuality: draftQuality ?? this.draftQuality,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      sourceVideoPath: sourceVideoPath ?? this.sourceVideoPath,
      geminiFileUri: geminiFileUri ?? this.geminiFileUri,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'model_name': modelName,
      'draft_quality': draftQuality,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'thumbnail_path': thumbnailPath,
      'source_video_path': sourceVideoPath,
      'gemini_file_uri': geminiFileUri,
    };
  }

  factory Project.fromMap(Map<String, dynamic> map) {
    return Project(
      id: map['id'],
      name: map['name'],
      modelName: map['model_name'],
      draftQuality: map['draft_quality'],
      createdAt: DateTime.parse(map['created_at']),
      updatedAt: DateTime.parse(map['updated_at']),
      thumbnailPath: map['thumbnail_path'],
      sourceVideoPath: map['source_video_path'],
      geminiFileUri: map['gemini_file_uri'],
    );
  }
}

class ChatMessage {
  final int? id;
  final int projectId;
  final bool isUser;
  final String content;
  final String? videoPath;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;

  ChatMessage({
    this.id,
    required this.projectId,
    required this.isUser,
    required this.content,
    this.videoPath,
    this.metadata,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'project_id': projectId,
      'is_user': isUser ? 1 : 0,
      'content': content,
      'video_path': videoPath,
      'metadata': metadata != null ? jsonEncode(metadata) : null,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    return ChatMessage(
      id: map['id'],
      projectId: map['project_id'],
      isUser: map['is_user'] == 1,
      content: map['content'],
      videoPath: map['video_path'],
      metadata: map['metadata'] != null ? jsonDecode(map['metadata']) : null,
      createdAt: DateTime.parse(map['created_at']),
    );
  }
}

class VideoSegment {
  final double start;
  final double end;

  VideoSegment({required this.start, required this.end});

  factory VideoSegment.fromJson(Map<String, dynamic> json) {
    return VideoSegment(
      start: (json['start'] as num).toDouble(),
      end: (json['end'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'start': start,
      'end': end,
    };
  }
}
