import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/supabase_service.dart';
import 'package:sattam_app/l10n/app_localizations.dart';

class CasesScreen extends StatefulWidget {
  const CasesScreen({super.key});

  @override
  State<CasesScreen> createState() => _CasesScreenState();
}

class _CasesScreenState extends State<CasesScreen> {
  List<Map<String, dynamic>> _cases = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadCases();
  }

  Future<void> _loadCases() async {
    setState(() => _isLoading = true);
    try {
      final cases = await SupabaseService.getCases();
      if (mounted) {
        setState(() {
          _cases = cases;
          _isLoading = false;
        });
      }
      } catch (e) {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to load cases. Please try again.'), backgroundColor: Colors.red),
          );
        }
      }
  }

  Future<void> _showAddCaseModal() async {
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    final l10n = AppLocalizations.of(context)!;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.addNewCase,
                style: AppTheme.font(
                  color: context.colors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: titleController,
                style: TextStyle(color: context.colors.textPrimary),
                decoration: InputDecoration(
                  labelText: l10n.caseTitle,
                  labelStyle: TextStyle(color: context.colors.textMuted),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.colors.textMuted)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descriptionController,
                style: TextStyle(color: context.colors.textPrimary),
                decoration: InputDecoration(
                  labelText: l10n.descriptionOptional,
                  labelStyle: TextStyle(color: context.colors.textMuted),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: context.colors.textMuted)),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: context.colors.primary),
                  onPressed: () async {
                    if (titleController.text.trim().isEmpty) return;
                    Navigator.pop(context);
                    
                    try {
                      await SupabaseService.createCase(
                        title: titleController.text.trim(),
                        description: descriptionController.text.trim(),
                      );
                      _loadCases();
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Could not save case. Please try again.'), backgroundColor: Colors.red),
                        );
                      }
                    }
                  },
                  child: Text(l10n.saveCase, style: const TextStyle(color: Colors.white)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: context.colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        title: Text(l10n.myCases, style: AppTheme.font(color: AppTheme.ivory, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: Icon(Icons.add_rounded, color: AppTheme.gold),
            onPressed: _showAddCaseModal,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: context.colors.primary))
          : _cases.isEmpty
              ? _buildEmptyState(l10n)
              : _buildCasesList(),
    );
  }

  Widget _buildEmptyState(AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.folder_open_rounded, size: 64, color: context.colors.textMuted),
          const SizedBox(height: 16),
          Text(
            l10n.noActiveCases,
            style: AppTheme.font(color: context.colors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.keepTrackHere,
            style: AppTheme.font(color: context.colors.textMuted, fontSize: 14),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _showAddCaseModal,
            icon: const Icon(Icons.add),
            label: Text(l10n.addCase),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.primary,
              foregroundColor: Colors.white,
            ),
          )
        ],
      ),
    );
  }

  Future<void> _confirmDeleteCase(Map<String, dynamic> caseData) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: dialogCtx.colors.surface,
        title: Text('Delete Case?', style: AppTheme.font(color: dialogCtx.colors.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'This will permanently delete "${caseData['title']}". This action cannot be undone.',
          style: AppTheme.font(color: dialogCtx.colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: AppTheme.font(color: dialogCtx.colors.textPrimary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text('Delete', style: AppTheme.font(color: dialogCtx.colors.sosRed, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await SupabaseService.deleteCase(caseData['id'].toString());
      if (mounted) _loadCases();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete case. Please try again.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Widget _buildCasesList() {
    return ListView.builder(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 100),
      itemCount: _cases.length,
      itemBuilder: (context, index) {
        final caseData = _cases[index];
        return Card(
          color: context.colors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: CircleAvatar(
              backgroundColor: context.colors.primary.withValues(alpha: 0.2),
              child: Icon(Icons.gavel_rounded, color: context.colors.primary),
            ),
            title: Text(
              caseData['title'],
              style: AppTheme.font(color: context.colors.textPrimary, fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  'Status: ${caseData['status']}',
                  style: AppTheme.font(color: context.colors.primary, fontWeight: FontWeight.w500),
                ),
                if (caseData['description'] != null && caseData['description'].toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    caseData['description'],
                    style: AppTheme.font(color: context.colors.textMuted),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ]
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.share_outlined, color: context.colors.primary),
                  tooltip: 'Share with lawyer',
                  onPressed: () => _openShareSheet(caseData),
                ),
                IconButton(
                  icon: Icon(Icons.delete_outline_rounded, color: context.colors.sosRed),
                  tooltip: 'Delete case',
                  onPressed: () => _confirmDeleteCase(caseData),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openShareSheet(Map<String, dynamic> caseData) async {
    final caseId = caseData['id'].toString();
    final title = caseData['title']?.toString() ?? 'Case';
    List<Map<String, dynamic>> shares = [];
    List<Map<String, dynamic>> verifiedLawyers = [];
    String? loadError;
    try {
      shares = await SupabaseService.getCaseShares(caseId);
      verifiedLawyers = await SupabaseService.getVerifiedLawyers();
    } catch (_) {
      loadError = 'Could not load sharing settings. Please try again.';
    }
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final byLawyer = {
            for (final s in shares) s['lawyer_id']?.toString() ?? '': s['allow_case_details'] == true,
          };
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Share "$title"',
                    style: AppTheme.font(color: ctx.colors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Only case details (title, status, next hearing, description) are shared with a verified lawyer you allow. Chats, Evidence Locker files, and Judgments stay private.',
                    style: AppTheme.font(color: ctx.colors.textMuted, fontSize: 12.5, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  if (loadError != null)
                    Text(loadError, style: AppTheme.font(color: ctx.colors.sosRed, fontSize: 13))
                  else if (verifiedLawyers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No verified lawyers are available yet.',
                        style: AppTheme.font(color: ctx.colors.textMuted, fontSize: 13.5),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.45),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: verifiedLawyers.length,
                        itemBuilder: (_, i) {
                          final l = verifiedLawyers[i];
                          final lawyerId = l['id'].toString();
                          final allowed = byLawyer[lawyerId] == true;
                          return SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l['name']?.toString() ?? 'Verified Lawyer', style: AppTheme.font(color: ctx.colors.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Text('${l['specialization'] ?? ''} • ${l['location'] ?? ''}', style: AppTheme.font(color: ctx.colors.textMuted, fontSize: 12)),
                            value: allowed,
                            onChanged: (next) async {
                              try {
                                if (next) {
                                  await SupabaseService.setCaseShare(
                                    caseId: caseId,
                                    lawyerId: lawyerId,
                                    allowCaseDetails: true,
                                  );
                                } else {
                                  await SupabaseService.revokeCaseShare(
                                    caseId: caseId,
                                    lawyerId: lawyerId,
                                  );
                                }
                                final updated = await SupabaseService.getCaseShares(caseId);
                                if (ctx.mounted) setSheetState(() => shares = updated);
                              } catch (_) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(content: Text('Could not update sharing setting.')),
                                  );
                                }
                              }
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
