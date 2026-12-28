import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';

class SupabaseService {
  static const String _supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://gtfctrbfbkcubsswfhze.supabase.co',
  );
  static const String _supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imd0ZmN0cmJmYmtjdWJzc3dmaHplIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODM3ODEyMzksImV4cCI6MjA5OTM1NzIzOX0.kgaBxdTjkggcFvN_yUc7Q6VF280bdgEtiO9joiQxsFk',
  );

  static const String _webClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue: '507974029556-435akl98gipvl52dvuomj9meqm68b7p1.apps.googleusercontent.com',
  );
  static const String _iosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '',
  );

  static Future<void> initialize() async {
    await Supabase.initialize(
      url: _supabaseUrl,
      // ignore: deprecated_member_use
      anonKey: _supabaseAnonKey,
    );
  }

  static SupabaseClient get client => Supabase.instance.client;

  // ==========================================
  // AUTHENTICATION API
  // ==========================================

  static Future<void> signInWithGoogle() async {
    final GoogleSignIn googleSignIn = GoogleSignIn(
      serverClientId: _webClientId,
      clientId: _iosClientId.isNotEmpty ? _iosClientId : null,
    );

    final googleUser = await googleSignIn.signIn();
    if (googleUser == null) {
      throw Exception('Google sign-in was canceled.');
    }

    final googleAuth = await googleUser.authentication;
    final idToken = googleAuth.idToken;
    final accessToken = googleAuth.accessToken;

    if (idToken == null) {
      throw Exception('No ID Token found.');
    }

    await client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: accessToken,
    );
  }

  // ==========================================
  // CASES API
  // ==========================================

  static Future<List<Map<String, dynamic>>> getCases() async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];
    final response = await client
        .from('cases')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  static Future<void> createCase({
    required String title,
    String status = 'Pending',
    String? nextHearing,
    String? description,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not logged in');

    await client.from('cases').insert({
      'user_id': userId,
      'title': title,
      'status': status,
      'next_hearing': ?nextHearing,
      'description': ?description,
    });
  }

  static Future<void> deleteCase(String caseId) async {
    await client.from('cases').delete().eq('id', caseId);
  }

  static Future<void> deleteChatSession(String sessionId) async {
    // Messages cascade-delete via FK messages.session_id -> chat_sessions.id
    await client.from('chat_sessions').delete().eq('id', sessionId);
  }

  static Future<void> sendPasswordResetEmail(String email) async {
    await client.auth.resetPasswordForEmail(email);
  }

  /// Calls the backend DELETE /account endpoint (deletes storage files first, then auth.users).
  /// Clears local Evidence Locker PIN/consent prefs and signs out only after server success.
  static Future<({bool ok, String message})> deleteAccount() async {
    final token = client.auth.currentSession?.accessToken;
    if (token == null) {
      return (ok: false, message: 'Please sign in again before deleting your account.');
    }
    const apiBase = String.fromEnvironment(
      'BACKEND_API_URL',
      defaultValue: 'https://sattam-ai-qr4d.onrender.com',
    );
    try {
      final resp = await http.delete(
        Uri.parse('$apiBase/account'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 45));
      if (resp.statusCode != 200) {
        return (
          ok: false,
          message: resp.statusCode == 503
              ? 'Account deletion is not yet configured on the server. Please use the deletion request page or try later.'
              : 'Could not finish deleting all account data. Please retry in a moment.',
        );
      }
      final prefs = await SharedPreferences.getInstance();
      for (final key in [
        'locker_pin',
        'locker_pin_hash',
        'locker_pin_salt',
        'locker_failed_attempts',
        'locker_lockout_until',
        'locker_biometric_enabled',
        'ai_provider_consent_v1',
        crossChatMemoryPrefKey,
      ]) {
        await prefs.remove(key);
      }
      await client.auth.signOut();
      return (ok: true, message: 'Your account and stored data have been deleted.');
    } catch (_) {
      return (ok: false, message: 'Network error while deleting account. Nothing was signed out — please retry.');
    }
  }

  // ==========================================
  // CHAT HISTORY API
  // ==========================================

  static Future<List<Map<String, dynamic>>> getChatSessions() async {
    final response = await client
        .from('chat_sessions')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  static Future<String> createChatSession({String title = 'New Conversation'}) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not logged in');

    final response = await client.from('chat_sessions').insert({
      'user_id': userId,
      'title': title,
    }).select('id').single();
    
    return response['id'] as String;
  }

  static Future<List<Map<String, dynamic>>> getMessages(String sessionId) async {
    final response = await client
        .from('messages')
        .select()
        .eq('session_id', sessionId)
        .order('created_at', ascending: true);
    return List<Map<String, dynamic>>.from(response);
  }

  static const String crossChatMemoryPrefKey = 'cross_chat_memory_enabled';

  /// Fetches brief user-only snippets from this user's own recent previous chats
  /// (strictly scoped by RLS + explicit user_id filter). Returns [] on any error.
  static Future<List<String>> getPreviousChatSnippets({
    String? excludeSessionId,
    int maxSessions = 5,
    int maxMessagesPerSession = 3,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return const [];
    try {
      final rawSessions = await client
          .from('chat_sessions')
          .select('id, title')
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(maxSessions + 1);
      final sessions = List<Map<String, dynamic>>.from(rawSessions)
          .where((s) => s['id']?.toString() != excludeSessionId)
          .take(maxSessions)
          .toList();
      if (sessions.isEmpty) return const [];

      final ids = sessions.map((s) => s['id'].toString()).toList();
      final rawMsgs = await client
          .from('messages')
          .select('session_id, content')
          .inFilter('session_id', ids)
          .eq('role', 'user')
          .order('created_at', ascending: false)
          .limit(maxSessions * maxMessagesPerSession * 2);

      final grouped = <String, List<String>>{};
      for (final m in List<Map<String, dynamic>>.from(rawMsgs)) {
        final sid = m['session_id']?.toString() ?? '';
        final content = (m['content']?.toString() ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
        if (sid.isEmpty || content.isEmpty) continue;
        final list = grouped.putIfAbsent(sid, () => <String>[]);
        if (list.length < maxMessagesPerSession) {
          list.add(content.length > 120 ? '${content.substring(0, 117)}...' : content);
        }
      }

      final out = <String>[];
      for (final s in sessions) {
        final sid = s['id'].toString();
        final msgs = grouped[sid];
        if (msgs == null || msgs.isEmpty) continue;
        final title = (s['title']?.toString() ?? 'Previous chat').trim();
        final line = '$title: ${msgs.reversed.join(' | ')}';
        out.add(line.length > 320 ? '${line.substring(0, 317)}...' : line);
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveMessage({
    required String sessionId,
    required String role,
    required String content,
  }) async {
    await client.from('messages').insert({
      'session_id': sessionId,
      'role': role,
      'content': content,
    });
  }

  // ==========================================
  // PHASE 3: LAWYERS & PROFILES API
  // ==========================================

  static Future<Map<String, dynamic>?> getProfile() async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return null;
    
    try {
      final response = await client.from('profiles').select().eq('id', userId).maybeSingle();
      return response;
    } catch (e) {
      return null;
    }
  }

  static Future<void> createProfile(String name) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not logged in');

    await client.from('profiles').upsert({
      'id': userId,
      'name': name,
      'role': 'citizen',
    });
  }

  static Future<List<Map<String, dynamic>>> getVerifiedLawyers() async {
    final response = await client
        .from('lawyers')
        .select()
        .eq('status', 'verified')
        .order('rating', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  static Future<void> applyForLawyerVerification({
    required String name,
    required String barCouncilId,
    required String specialization,
    required String experience,
    required String location,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not logged in');

    await client.from('lawyers').upsert({
      'id': userId,
      'name': name,
      'bar_council_id': barCouncilId,
      'specialization': specialization,
      'experience': experience,
      'location': location,
      'status': 'pending',
    });
    // Role promotion to 'lawyer' must happen server-side upon admin verification.
  }

  // ==========================================
  // OPT-IN CASE SHARING & ADMIN VERIFICATION
  // ==========================================

  static Future<List<Map<String, dynamic>>> getCaseShares(String caseId) async {
    final response = await client
        .from('case_shares')
        .select('case_id, lawyer_id, allow_case_details, lawyers(name, specialization, location)')
        .eq('case_id', caseId);
    return List<Map<String, dynamic>>.from(response);
  }

  static Future<void> setCaseShare({
    required String caseId,
    required String lawyerId,
    required bool allowCaseDetails,
  }) async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) throw Exception('Not logged in');
    await client.from('case_shares').upsert(
      {
        'case_id': caseId,
        'user_id': userId,
        'lawyer_id': lawyerId,
        'allow_case_details': allowCaseDetails,
      },
      onConflict: 'case_id,lawyer_id',
    );
  }

  static Future<void> revokeCaseShare({
    required String caseId,
    required String lawyerId,
  }) async {
    await client
        .from('case_shares')
        .delete()
        .eq('case_id', caseId)
        .eq('lawyer_id', lawyerId);
  }

  static Future<List<Map<String, dynamic>>> getSharedCasesForLawyer() async {
    final userId = client.auth.currentUser?.id;
    if (userId == null) return [];
    final response = await client
        .from('case_shares')
        .select('case_id, allow_case_details, cases(id, title, status, next_hearing, description, created_at)')
        .eq('lawyer_id', userId)
        .eq('allow_case_details', true)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  static Future<List<Map<String, dynamic>>> getAllLawyersForAdmin() async {
    final response = await client
        .from('lawyers')
        .select()
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
  }

  static Future<void> adminReviewLawyer({
    required String lawyerId,
    required String status,
  }) async {
    await client.rpc('admin_review_lawyer', params: {
      'target_lawyer_id': lawyerId,
      'new_status': status,
    });
  }
}
