import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sattam_app/services/supabase_service.dart';

class EvidenceFile {
  final String id;
  final String userId;
  final String fileName;
  final String fileUrl;
  final String fileType;
  final int size;
  final DateTime createdAt;
  final String category;

  EvidenceFile({
    required this.id,
    required this.userId,
    required this.fileName,
    required this.fileUrl,
    required this.fileType,
    required this.size,
    required this.createdAt,
    required this.category,
  });

  factory EvidenceFile.fromJson(Map<String, dynamic> json) {
    return EvidenceFile(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      fileName: json['file_name'] as String,
      fileUrl: json['file_url'] as String,
      fileType: json['file_type'] as String,
      size: int.tryParse(json['size'].toString()) ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      category: json['category'] as String,
    );
  }
}

class EvidenceService {
  static SupabaseClient get _client => SupabaseService.client;
  static const String _bucketName = 'evidence_files';
  static const String _tableName = 'evidence';

  /// Extract the storage object path from either a raw path or a Supabase URL.
  static String? _extractStoragePath(String storedValue) {
    if (!storedValue.startsWith('http')) {
      return storedValue;
    }
    final marker = '/$_bucketName/';
    final idx = storedValue.indexOf(marker);
    if (idx == -1) return null;
    final after = storedValue.substring(idx + marker.length);
    final queryIdx = after.indexOf('?');
    return queryIdx == -1 ? after : after.substring(0, queryIdx);
  }

  /// Fetch all evidence files for the current user with short-lived signed URLs
  static Future<List<EvidenceFile>> getUserEvidence() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];

    final response = await _client
        .from(_tableName)
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    final List<dynamic> data = response;
    final files = <EvidenceFile>[];
    for (final raw in data) {
      final map = Map<String, dynamic>.from(raw as Map);
      final storagePath = _extractStoragePath(map['file_url'] as String? ?? '');
      if (storagePath != null && storagePath.isNotEmpty) {
        try {
          map['file_url'] = await _client.storage
              .from(_bucketName)
              .createSignedUrl(storagePath, 3600);
        } catch (_) {
          // Keep stored value if signing fails (e.g. legacy external URL)
        }
      }
      files.add(EvidenceFile.fromJson(map));
    }
    return files;
  }

  /// Upload a file to Supabase Storage and create a record in the database
  static Future<EvidenceFile?> uploadFile({
    required File file,
    required String fileName,
    required String fileType,
    String category = 'Uncategorized',
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) throw Exception('User not logged in');

      // 1. Upload file to Supabase Storage (private bucket)
      final safeFileName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9.\-]'), '_');
      final filePath = '$userId/${DateTime.now().millisecondsSinceEpoch}_$safeFileName';
      
      await _client.storage.from(_bucketName).upload(
        filePath,
        file,
        fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
      );

      // 2. Get file size
      final int fileSize = await file.length();

      // 3. Insert metadata into the evidence table (store storage path, not public URL)
      final response = await _client.from(_tableName).insert({
        'user_id': userId,
        'file_name': fileName,
        'file_url': filePath,
        'file_type': fileType,
        'size': fileSize,
        'category': category,
      }).select().single();

      final map = Map<String, dynamic>.from(response);
      map['file_url'] = await _client.storage
          .from(_bucketName)
          .createSignedUrl(filePath, 3600);

      return EvidenceFile.fromJson(map);
    } catch (e) {
      rethrow;
    }
  }

  /// Delete a file from storage first, then its DB row.
  /// If storage deletion fails, the DB row is kept so a retry can finish cleanup.
  static Future<bool> deleteFile(EvidenceFile evidence) async {
    try {
      final storagePath = _extractStoragePath(evidence.fileUrl);
      if (storagePath != null && storagePath.isNotEmpty) {
        final removed = await _client.storage.from(_bucketName).remove([storagePath]);
        // Only treat an explicit empty-error throw as failure; Supabase returns removed FileObjects.
        if (removed.isEmpty) {
          // Verify whether the object still exists before deleting the DB row.
          final slash = storagePath.lastIndexOf('/');
          final folder = slash == -1 ? '' : storagePath.substring(0, slash);
          final name = slash == -1 ? storagePath : storagePath.substring(slash + 1);
          final remaining = await _client.storage
              .from(_bucketName)
              .list(path: folder, searchOptions: SearchOptions(search: name, limit: 10));
          if (remaining.any((o) => o.name == name)) {
            return false;
          }
        }
      }

      // Delete from DB only after storage file is removed (or confirmed absent)
      await _client.from(_tableName).delete().eq('id', evidence.id);
      return true;
    } catch (_) {
      return false;
    }
  }
}
