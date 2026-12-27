import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../theme/app_theme.dart';
import 'generate_document_screen.dart';
import '../models/law_models.dart';
import '../services/law_service.dart';
import 'act_list_screen.dart';
import 'evidence_locker/locker_auth_screen.dart';
import 'documents_screen.dart';
import 'judgment_qa_screen.dart';
import 'package:sattam_app/l10n/app_localizations.dart';
import '../services/supabase_service.dart';
import '../services/notification_service.dart';
import '../models/notification_model.dart';
import 'notifications_screen.dart';
import 'laws_search_screen.dart';
import '../models/user_case.dart';
import '../services/case_service.dart';
import 'widgets/add_case_bottom_sheet.dart';
import 'settings_screen.dart' show showLanguagePicker;
import '../main.dart' show appLocale;
class HomeScreen extends StatefulWidget {
  final void Function(String? query) onChatTap;

  final VoidCallback onLawyersTap;

  const HomeScreen({super.key, required this.onChatTap, required this.onLawyersTap});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = SupabaseService.client.auth.currentUser;
    final fullName = user?.userMetadata?['full_name'] as String? ?? 'User';
    
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
      backgroundColor: context.colors.bgBase,
      body: ListView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          _buildHeader(context, l10n, fullName.split(' ').first),
          Transform.translate(
            offset: const Offset(0, -56),
            child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildAskCard(context, l10n),
                const SizedBox(height: 10),
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(child: _buildHearingCard(context, l10n)),
                    const SizedBox(width: 10),
                    Expanded(child: Column(children: [
                      _buildTile(context, Icons.description_outlined, _t('Draft', l10n.generateDocument), 'Notice, RTI',
                          () => _open(GenerateDocumentScreen())),
                      const SizedBox(height: 10),
                      _buildTile(context, Icons.menu_book_outlined, _t('Laws', l10n.exploreCategories), 'Acts, sections',
                          () => _open(const LawsSearchScreen())),
                    ])),
                  ]),
                ),
                const SizedBox(height: 10),
                _tileRow([
                  _buildTile(context, Icons.lock_outline_rounded, _t('Locker', 'Evidence Locker'), 'Evidence',
                      () => _open(const LockerAuthScreen())),
                  _buildTile(context, Icons.balance_rounded, l10n.lawyers, 'Consult',
                      widget.onLawyersTap),
                ]),
                const SizedBox(height: 8),
                _tileRow([
                  _buildTile(context, Icons.picture_as_pdf_outlined, _t('Documents', l10n.generateLegalDocuments), 'Legal PDF',
                      () => _open(const DocumentsScreen())),
                  _buildTile(context, Icons.gavel_outlined, _t('Judgment', 'Judgment'), 'Ask PDF',
                      () => _open(const JudgmentQaScreen())),
                ]),
                const SizedBox(height: 24),
                _buildMyCasesSection(context, l10n),
                const SizedBox(height: 24),
                Text(l10n.exploreCategories,
                    style: AppTheme.font(color: context.colors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                _buildCategories(),
              ],
            ),
          ),
          ),
        ],
      ),
      ),
    );
  }

  void _open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Widget _buildHeader(BuildContext context, AppLocalizations l10n, String name) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 80),
      decoration: const BoxDecoration(
        color: AppTheme.burgundy,
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(56)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('SattamAI',
                    style: AppTheme.font(color: AppTheme.gold, fontSize: 20, fontWeight: FontWeight.w700)),
              ),
              InkWell(
                onTap: () => showLanguagePicker(context),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.plum,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.gold.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language_rounded, color: AppTheme.gold, size: 15),
                      const SizedBox(width: 4),
                      Text(
                        appLocale.value.languageCode.toUpperCase(),
                        style: AppTheme.font(color: AppTheme.ivory, fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              StreamBuilder<List<AppNotification>>(
                stream: NotificationService.streamUserNotifications(),
                builder: (context, snapshot) {
                  final unread = snapshot.data?.where((n) => !n.isRead).length ?? 0;
                  return IconButton(
                    onPressed: () => _open(const NotificationsScreen()),
                    icon: Badge(
                      isLabelVisible: unread > 0,
                      smallSize: 8,
                      child: const Icon(Icons.notifications_none_rounded, color: AppTheme.gold),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(_t('Your rights,\nmade clear', l10n.howCanWeHelp),
                    style: AppTheme.font(color: AppTheme.ivory, fontSize: 32, height: 1.15, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 12),
              const CircleAvatar(
                radius: 42,
                backgroundColor: AppTheme.plum,
                child: Icon(Icons.gavel_rounded, color: AppTheme.gold, size: 44),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(l10n.welcomeUser(name), style: AppTheme.font(color: AppTheme.ivory, fontSize: 15)),
        ],
      ),
    );
  }

  String _t(String english, String other) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : other;

  Widget _buildAskCard(BuildContext context, AppLocalizations l10n) {
    return SmoothBounce(
      onTap: () => widget.onChatTap(null),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: AppTheme.gold, borderRadius: BorderRadius.circular(40)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_t('Ask SattamAI', l10n.askAi),
                  style: AppTheme.font(color: AppTheme.burgundy, fontSize: 24, fontWeight: FontWeight.w700)),
              if (_t('y', '') == 'y')
                Text('Answers in simple language',
                    style: AppTheme.font(color: AppTheme.burgundy, fontSize: 14)),
            ]),
          ),
          const SizedBox(width: 12),
          const CircleAvatar(
            radius: 24,
            backgroundColor: AppTheme.burgundy,
            child: Icon(Icons.arrow_outward_rounded, color: AppTheme.gold),
          ),
        ]),
      ),
    );
  }

  Widget _buildHearingCard(BuildContext context, AppLocalizations l10n) {
    return FutureBuilder<List<UserCase>>(
      future: CaseService.getUserCases(),
      builder: (context, snapshot) {
        final today = DateUtils.dateOnly(DateTime.now());
        final upcoming = (snapshot.data ?? <UserCase>[])
            .where((c) => c.nextHearingDate != null && !c.nextHearingDate!.toLocal().isBefore(today))
            .toList()
          ..sort((a, b) => a.nextHearingDate!.compareTo(b.nextHearingDate!));
        final next = upcoming.isEmpty ? null : upcoming.first;
        final date = next?.nextHearingDate!.toLocal();
        final style = AppTheme.font(color: AppTheme.ivory, fontSize: 15);
        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(color: AppTheme.burgundy, borderRadius: BorderRadius.circular(32)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_t('Next hearing', l10n.myCases), style: style),
            const SizedBox(height: 12),
            Text(date == null ? '–' : '${date.day}',
                style: AppTheme.font(color: AppTheme.gold, fontSize: 64, height: 1.1, fontWeight: FontWeight.w700)),
            if (date != null)
              Text(DateFormat.MMMM(Localizations.localeOf(context).toString()).format(date),
                  style: style.copyWith(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Text(next?.title ?? _t('No hearing scheduled', l10n.noActiveCases), style: style),
          ]),
        );
      },
    );
  }

  Widget _tileRow(List<Widget> tiles) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [Expanded(child: tiles[0]), const SizedBox(width: 8), Expanded(child: tiles[1])],
      ),
    );
  }

  Widget _buildTile(BuildContext context, IconData icon, String title, String? subtitle, VoidCallback onTap) {
    return SmoothBounce(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: context.colors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: context.colors.secondary),
            const SizedBox(height: 12),
            Text(title,
                style: AppTheme.font(color: context.colors.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
            if (subtitle != null && _t('y', '') == 'y')
              Text(subtitle, style: AppTheme.font(color: context.colors.textMuted, fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _buildCategories() {
    return FutureBuilder<List<LawCategory>>(
      future: LawService.getLawCategories(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Center(child: CircularProgressIndicator(color: context.colors.primary));
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return Text('Failed to load laws', style: AppTheme.font(color: context.colors.textMuted));
        }
        return Column(
          children: [
            for (final category in snapshot.data!)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: context.colors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: context.colors.borderSubtle),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(ActListScreen(category: category)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _getLocalizedCategoryName(context, category.name),
                                  style: AppTheme.font(
                                    color: context.colors.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${category.acts.length} ${category.acts.length == 1 ? 'Act' : 'Acts'}',
                                  style: AppTheme.font(
                                    color: context.colors.textMuted,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: context.colors.secondary),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String _getLocalizedCategoryName(BuildContext context, String englishName) {
    final l10n = AppLocalizations.of(context)!;
    switch (englishName) {
      case 'Criminal Law': return l10n.catCriminalLaw;
      case 'Traffic & Motor': return l10n.catTrafficMotor;
      case 'Consumer Law': return l10n.catConsumerLaw;
      case 'Labour Law': return l10n.catLabourLaw;
      case 'Family Law': return l10n.catFamilyLaw;
      case 'Cyber Law': return l10n.catCyberLaw;
      default: return englishName;
    }
  }

  Widget _buildMyCasesSection(BuildContext context, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.myCases,
              style: AppTheme.font(
                color: context.colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton(
              onPressed: () => _showAddCaseBottomSheet(context),
              child: Text(
                l10n.addCase,
                style: AppTheme.font(
                  color: context.colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 140,
          child: FutureBuilder<List<UserCase>>(
            future: CaseService.getUserCases(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Center(child: CircularProgressIndicator(color: context.colors.primary));
              }
              if (snapshot.hasError || !snapshot.hasData || snapshot.data!.isEmpty) {
                return _buildEmptyCasesCard(context, l10n);
              }

              final cases = snapshot.data!;
              return ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: cases.length,
                separatorBuilder: (context, index) => const SizedBox(width: 16),
                itemBuilder: (context, index) {
                  final userCase = cases[index];
                  return _buildCaseCard(context, userCase);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyCasesCard(BuildContext context, AppLocalizations l10n) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.colors.borderSubtle),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.folder_open_rounded, color: context.colors.textMuted, size: 32),
          const SizedBox(height: 12),
          Text(
            l10n.noActiveCases,
            style: AppTheme.font(
              color: context.colors.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.keepTrackHere,
            style: AppTheme.font(
              color: context.colors.textMuted,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCaseCard(BuildContext context, UserCase userCase) {
    return Container(
      width: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.colors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  userCase.title,
                  style: AppTheme.font(
                    color: context.colors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: userCase.status == 'Active' ? context.colors.secondary.withValues(alpha: 0.2) : context.colors.textMuted.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  userCase.status,
                  style: AppTheme.font(
                    color: userCase.status == 'Active' ? context.colors.secondary : context.colors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (userCase.description != null && userCase.description!.isNotEmpty)
            Expanded(
              child: Text(
                userCase.description!,
                style: AppTheme.font(
                  color: context.colors.textMuted,
                  fontSize: 13,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            )
          else
            const Spacer(),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.calendar_month_rounded, color: context.colors.primary, size: 14),
              const SizedBox(width: 4),
              Text(
                'Created: ${userCase.createdAt.day}/${userCase.createdAt.month}/${userCase.createdAt.year}',
                style: AppTheme.font(
                  color: context.colors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAddCaseBottomSheet(BuildContext context) async {
    final result = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddCaseBottomSheet(),
    );

    if (result == true && mounted) {
      setState(() {}); // Refresh the future builder
    }
  }
}

class SmoothBounce extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;

  const SmoothBounce({super.key, required this.child, required this.onTap});

  @override
  State<SmoothBounce> createState() => _SmoothBounceState();
}

class _SmoothBounceState extends State<SmoothBounce> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween<double>(begin: 1.0, end: 0.98).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic)
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onTapCancel: () => _controller.reverse(),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) => Transform.scale(
          scale: _scale.value,
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
