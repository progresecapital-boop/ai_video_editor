import 'dart:io';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite/sqflite.dart';
import 'package:ai_video_editor/features/smart_editor/domain/models.dart';

class VideoDatabase {
  static final VideoDatabase instance = VideoDatabase._init();
  static Database? _database;

  VideoDatabase._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('ai_video_editor.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getApplicationDocumentsDirectory();
    final path = join(dbPath.path, filePath);


    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE projects ADD COLUMN source_video_path TEXT');
      await db.execute('ALTER TABLE projects ADD COLUMN gemini_file_uri TEXT');
    }
  }

  Future<void> _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const boolType = 'INTEGER NOT NULL';
    const integerType = 'INTEGER NOT NULL';
    const nullableTextType = 'TEXT';

    await db.execute('''
CREATE TABLE projects (
  id $idType,
  name $textType,
  model_name $textType,
  draft_quality $textType,
  created_at $textType,
  updated_at $textType,
  thumbnail_path $nullableTextType,
  source_video_path $nullableTextType,
  gemini_file_uri $nullableTextType
)
''');

    await db.execute('''
CREATE TABLE messages (
  id $idType,
  project_id $integerType,
  is_user $boolType,
  content $textType,
  video_path $nullableTextType,
  metadata $nullableTextType,
  created_at $textType,
  FOREIGN KEY (project_id) REFERENCES projects (id) ON DELETE CASCADE
)
''');
  }

  // Project Operations
  Future<Project> createProject(Project project) async {
    final db = await instance.database;
    final id = await db.insert('projects', project.toMap());
    return project.copyWith(id: id);
  }

  Future<Project> readProject(int id) async {
    final db = await instance.database;
    final maps = await db.query(
      'projects',
      columns: null,
      where: 'id = ?',
      whereArgs: [id],
    );

    if (maps.isNotEmpty) {
      return Project.fromMap(maps.first);
    } else {
      throw Exception('ID $id not found');
    }
  }

  Future<List<Project>> readAllProjects() async {
    final db = await instance.database;
    final result = await db.query('projects', orderBy: 'updated_at DESC');
    return result.map((json) => Project.fromMap(json)).toList();
  }

  Future<int> updateProject(Project project) async {
    final db = await instance.database;
    return db.update(
      'projects',
      project.toMap(),
      where: 'id = ?',
      whereArgs: [project.id],
    );
  }

  Future<int> deleteProject(int id) async {
    final db = await instance.database;
    return await db.delete(
      'projects',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Message Operations
  Future<ChatMessage> createMessage(ChatMessage message) async {
    final db = await instance.database;
    final id = await db.insert('messages', message.toMap());
    
    // Update project timestamp
    await db.rawUpdate(
      'UPDATE projects SET updated_at = ? WHERE id = ?',
      [DateTime.now().toIso8601String(), message.projectId]
    );

    return ChatMessage(
      id: id,
      projectId: message.projectId,
      isUser: message.isUser,
      content: message.content,
      videoPath: message.videoPath,
      metadata: message.metadata,
      createdAt: message.createdAt,
    );
  }

  Future<List<String>> getProjectVideoPaths(int projectId) async {
    final db = await instance.database;
    final result = await db.query(
      'messages',
      columns: ['video_path'],
      where: 'project_id = ? AND video_path IS NOT NULL',
      whereArgs: [projectId],
    );
    return result.map((r) => r['video_path'] as String).toList();
  }

  Future<List<ChatMessage>> readMessages(int projectId) async {
    final db = await instance.database;
    final result = await db.query(
      'messages',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'created_at ASC',
    );

    return result.map((json) => ChatMessage.fromMap(json)).toList();
  }

  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
