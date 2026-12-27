import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

/// Persistence, bookmarks, and retry-safe deletion for Judgment Q&A.
/// All tables and the private `judgment_files` bucket are RLS-protected per user.
class JudgmentService {
  static SupabaseClient get _client => SupabaseService.client;
  static const String _bucket = 'judgment_files';

  static String? get _uid => _client.auth.currentUser?.id;

  /// Uploads PDF to private storage and saves judgment metadata + extracted paragraphs.
  static Future<Map<String, dynamic>> saveJudgment({
    required File file,
    required String title,
    required int pageCount,
    required int paragraphCount,
    required int charCount,
    required List<Map<String, dynamic>> paragraphs,
  }) async {
    final userId = _uid;
    if (userId == null) throw Exception('User not signed in');

    final safeName = title.replaceAll(RegExp(r'[^a-zA-Z0-9.\-_]'), '_');
    final storagePath = '$userId/${DateTime.now().millisecondsSinceEpoch}_$safeName';

    await _client.storage.from(_bucket).upload(
          storagePath,
          file,
          fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
        );

    try {
      final row = await _client
          .from('judgments')
          .insert({
            'user_id': userId,
            'title': title,
            'storage_path': storagePath,
            'page_count': pageCount,
            'paragraph_count': paragraphCount,
            'char_count': charCount,
          })
          .select()
          .single();

      final judgmentId = row['id'] as String;
      // Bulk insert extracted paragraphs in batches of 100
      for (var i = 0; i < paragraphs.length; i += 100) {
        final slice = paragraphs.sublist(i, (i + 100 > paragraphs.length) ? paragraphs.length : i + 100);
        await _client.from('judgment_paragraphs').insert(
              slice
                  .map((p) => {
                        'judgment_id': judgmentId,
                        'page_num': p['page_num'],
                        'para_num': p['para_num'],
                        'doc_para_label': p['doc_para_label'],
                        'text': p['text'],
                      })
                  .toList(),
            );
      }
      return Map<String, dynamic>.from(row);
    } catch (_) {
      // Best-effort cleanup so failed DB inserts don't leave orphaned PDFs
      try {
        await _client.storage.from(_bucket).remove([storagePath]);
      } catch (_) {}
      rethrow;
    }
  }

  static Future<List<Map<String, dynamic>>> listJudgments({bool bookmarkedOnly = false}) async {
    var query = _client.from('judgments').select();
    if (bookmarkedOnly) {
      query = query.eq('is_bookmarked', true);
    }
    final res = await query.order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<List<Map<String, dynamic>>> getParagraphs(String judgmentId) async {
    final res = await _client
        .from('judgment_paragraphs')
        .select()
        .eq('judgment_id', judgmentId)
        .order('para_num', ascending: true);
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<List<Map<String, dynamic>>> getQaHistory(String judgmentId) async {
    final res = await _client
        .from('judgment_qa')
        .select()
        .eq('judgment_id', judgmentId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<List<Map<String, dynamic>>> listBookmarkedAnswers() async {
    final res = await _client
        .from('judgment_qa')
        .select('*, judgments(title)')
        .eq('is_bookmarked', true)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List);
  }

  static Future<void> saveOverview(String judgmentId, Map<String, dynamic> overview) async {
    await _client
        .from('judgments')
        .update({
          'overview_json': overview,
          'coverage_json': overview['coverage'],
        })
        .eq('id', judgmentId);
  }

  static Future<Map<String, dynamic>> saveQa({
    required String judgmentId,
    required String question,
    required String answer,
    required String status,
    required String speakerType,
    required List<Map<String, dynamic>> citations,
    required Map<String, dynamic> coverage,
  }) async {
    final row = await _client
        .from('judgment_qa')
        .insert({
          'judgment_id': judgmentId,
          'question': question,
          'answer': answer,
          'status': status,
          'speaker_type': speakerType,
          'citations_json': citations,
          'coverage_json': coverage,
        })
        .select()
        .single();
    return Map<String, dynamic>.from(row);
  }

  static Future<void> setJudgmentBookmark(String judgmentId, bool bookmarked) async {
    await _client.from('judgments').update({'is_bookmarked': bookmarked}).eq('id', judgmentId);
  }

  static Future<void> setAnswerBookmark(String qaId, bool bookmarked) async {
    await _client.from('judgment_qa').update({'is_bookmarked': bookmarked}).eq('id', qaId);
  }

  static Future<void> deleteQa(String qaId) async {
    await _client.from('judgment_qa').delete().eq('id', qaId);
  }

  /// Deletes the private PDF file FIRST; keeps DB row on storage failure so retry finishes cleanup.
  static Future<bool> deleteJudgment({required String judgmentId, required String storagePath}) async {
    try {
      if (storagePath.isNotEmpty) {
        final removed = await _client.storage.from(_bucket).remove([storagePath]);
        if (removed.isEmpty) {
          final slash = storagePath.lastIndexOf('/');
          final folder = slash == -1 ? '' : storagePath.substring(0, slash);
          final name = slash == -1 ? storagePath : storagePath.substring(slash + 1);
          final remaining = await _client.storage
              .from(_bucket)
              .list(path: folder, searchOptions: SearchOptions(search: name, limit: 10));
          if (remaining.any((o) => o.name == name)) {
            return false;
          }
        }
      }
      // Cascades judgment_paragraphs and judgment_qa rows automatically
      await _client.from('judgments').delete().eq('id', judgmentId);
      return true;
    } catch (_) {
      return false;
    }
  }
}
