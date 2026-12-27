import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';

/// Read-only view for verified lawyers showing ONLY cases explicitly shared by clients.
class SharedCasesScreen extends StatefulWidget {
  const SharedCasesScreen({super.key});

  @override
  State<SharedCasesScreen> createState() => _SharedCasesScreenState();
}

class _SharedCasesScreenState extends State<SharedCasesScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await SupabaseService.getSharedCasesForLawyer();
      if (mounted) {
        setState(() {
          _items = rows;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load shared cases.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        iconTheme: const IconThemeData(color: AppTheme.ivory),
        title: Text(
          'Shared Client Cases',
          style: AppTheme.font(color: AppTheme.ivory, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: colors.primary))
          : _error != null
              ? Center(child: Text(_error!, style: AppTheme.font(color: colors.sosRed)))
              : _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No client has shared case details with you yet.',
                          textAlign: TextAlign.center,
                          style: AppTheme.font(color: colors.textMuted, fontSize: 14),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _items.length,
                        itemBuilder: (ctx, i) {
                          final rawCase = _items[i]['cases'];
                          if (rawCase is! Map) return const SizedBox.shrink();
                          final c = Map<String, dynamic>.from(rawCase);
                          final desc = c['description']?.toString() ?? '';
                          final hearing = c['next_hearing']?.toString();
                          return Card(
                            color: colors.surface,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c['title']?.toString() ?? 'Case',
                                    style: AppTheme.font(color: colors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Status: ${c['status'] ?? 'Pending'}'
                                    '${hearing != null && hearing.isNotEmpty ? ' • Next hearing: $hearing' : ''}',
                                    style: AppTheme.font(color: colors.primary, fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                  if (desc.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(desc, style: AppTheme.font(color: colors.textMuted, fontSize: 13.5, height: 1.4)),
                                  ],
                                  const SizedBox(height: 8),
                                  Text(
                                    'Read-only • Chats, evidence & judgments are not shared.',
                                    style: AppTheme.font(color: colors.textMuted, fontSize: 11.5),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
