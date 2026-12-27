import 'package:flutter/material.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';

/// In-app admin screen strictly for verifying or rejecting lawyer applications.
/// Admins have ZERO RLS access to users' cases, chats, evidence, or judgments.
class AdminLawyersScreen extends StatefulWidget {
  const AdminLawyersScreen({super.key});

  @override
  State<AdminLawyersScreen> createState() => _AdminLawyersScreenState();
}

class _AdminLawyersScreenState extends State<AdminLawyersScreen> {
  List<Map<String, dynamic>> _lawyers = [];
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
      final rows = await SupabaseService.getAllLawyersForAdmin();
      if (mounted) {
        setState(() {
          _lawyers = rows;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load lawyer applications. Admin role required.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _review(Map<String, dynamic> lawyer, String status) async {
    final name = lawyer['name']?.toString() ?? 'this applicant';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        title: Text(
          status == 'verified' ? 'Verify Lawyer?' : 'Reject Application?',
          style: AppTheme.font(color: ctx.colors.textPrimary, fontWeight: FontWeight.bold),
        ),
        content: Text(
          status == 'verified'
              ? 'Approve "$name" after verifying Bar Council ID (${lawyer['bar_council_id']})?'
              : 'Mark "$name" as rejected?',
          style: AppTheme.font(color: ctx.colors.textMuted),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              status == 'verified' ? 'Verify' : 'Reject',
              style: TextStyle(
                color: status == 'verified' ? Colors.green.shade700 : ctx.colors.sosRed,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await SupabaseService.adminReviewLawyer(lawyerId: lawyer['id'].toString(), status: status);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Updated $name to $status.')),
        );
        _load();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update application status.'), backgroundColor: Colors.red),
        );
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
          'Verify Lawyers',
          style: AppTheme.font(color: AppTheme.ivory, fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: colors.primary))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: AppTheme.font(color: colors.sosRed))))
              : _lawyers.isEmpty
                  ? Center(
                      child: Text(
                        'No lawyer applications yet.',
                        style: AppTheme.font(color: colors.textMuted, fontSize: 14),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _lawyers.length,
                        itemBuilder: (ctx, i) {
                          final l = _lawyers[i];
                          final status = l['status']?.toString() ?? 'pending';
                          final badgeColor = switch (status) {
                            'verified' => Colors.green.shade700,
                            'rejected' => colors.sosRed,
                            _ => Colors.orange.shade800,
                          };
                          return Card(
                            color: colors.surface,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          l['name']?.toString() ?? 'Applicant',
                                          style: AppTheme.font(color: colors.textPrimary, fontSize: 15.5, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(status, style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.w700)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Bar Council ID: ${l['bar_council_id'] ?? '-'}\n'
                                    '${l['specialization'] ?? ''} • ${l['experience'] ?? ''} • ${l['location'] ?? ''}',
                                    style: AppTheme.font(color: colors.textMuted, fontSize: 13, height: 1.4),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      if (status != 'verified')
                                        ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700),
                                          onPressed: () => _review(l, 'verified'),
                                          icon: const Icon(Icons.verified_rounded, size: 16, color: Colors.white),
                                          label: const Text('Verify', style: TextStyle(color: Colors.white)),
                                        ),
                                      if (status != 'verified' && status != 'rejected') const SizedBox(width: 8),
                                      if (status != 'rejected')
                                        OutlinedButton(
                                          onPressed: () => _review(l, 'rejected'),
                                          style: OutlinedButton.styleFrom(foregroundColor: colors.sosRed),
                                          child: const Text('Reject'),
                                        ),
                                    ],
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
