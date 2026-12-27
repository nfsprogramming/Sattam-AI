import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/supabase_service.dart';
import 'login_screen.dart';
import 'edit_profile_screen.dart';
import 'lawyer_verification_screen.dart';
import 'shared_cases_screen.dart';
import 'admin_lawyers_screen.dart';
import 'evidence_locker/locker_auth_screen.dart';
import 'legal_document_screen.dart';
import 'settings_screen.dart';
import 'help_support_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _role = 'citizen';

  @override
  void initState() {
    super.initState();
    _loadRole();
  }

  Future<void> _loadRole() async {
    final profile = await SupabaseService.getProfile();
    final role = profile?['role']?.toString();
    if (mounted && role != null) {
      setState(() => _role = role);
    }
  }

  Future<void> _signOut(BuildContext context) async {
    await SupabaseService.client.auth.signOut();
    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Reading currentUser inside build ensures we grab the latest metadata if we refresh
    final user = SupabaseService.client.auth.currentUser;
    final fullName = user?.userMetadata?['full_name'] as String?;
    final avatarUrl = user?.userMetadata?['avatar_url'] as String?;

    return Scaffold(
      backgroundColor: colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        elevation: 0,
        title: Text(
          'Profile',
          style: AppTheme.font(
            color: AppTheme.ivory,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 8),
              CircleAvatar(
                radius: 36,
                backgroundColor: colors.primary.withValues(alpha: 0.14),
                backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null
                    ? Icon(Icons.person_rounded, size: 36, color: colors.primary)
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                fullName ?? user?.email ?? 'Unknown User',
                textAlign: TextAlign.center,
                style: AppTheme.font(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (fullName != null) ...[
                const SizedBox(height: 2),
                Text(
                  user?.email ?? '',
                  style: AppTheme.font(
                    color: colors.textOnSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 2),
              Text(
                'Sattam AI Member',
                style: AppTheme.font(
                  color: colors.textMuted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                  );
                  if (result == true) {
                    setState(() {}); // refresh the UI with new name
                  }
                },
                icon: const Icon(Icons.edit_rounded, size: 15),
                label: Text(
                  'Edit Profile',
                  style: AppTheme.font(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: colors.surface,
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.borderStrong),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  minimumSize: const Size(0, 36),
                ),
              ),
              const SizedBox(height: 20),
              _buildOptionGroup([
                _buildProfileOption(Icons.settings_rounded, 'Settings', onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                }),
                _buildProfileOption(Icons.gavel_rounded, 'Verify as Lawyer', onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LawyerVerificationScreen()));
                }),
                if (_role == 'lawyer')
                  _buildProfileOption(Icons.folder_shared_rounded, 'Shared Client Cases', onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const SharedCasesScreen()));
                  }),
                if (_role == 'admin')
                  _buildProfileOption(Icons.admin_panel_settings_rounded, 'Verify Lawyers (Admin)', onTap: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminLawyersScreen()));
                  }),
                _buildProfileOption(Icons.shield_rounded, 'Evidence Locker', onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LockerAuthScreen()));
                }),
              ]),
              const SizedBox(height: 12),
              _buildOptionGroup([
                _buildProfileOption(Icons.security_rounded, 'Privacy & Security', onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalDocumentScreen(
                    title: 'Privacy Policy',
                    type: LegalDocumentType.privacy,
                  )));
                }),
                _buildProfileOption(Icons.description_rounded, 'Terms & Conditions', onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalDocumentScreen(
                    title: 'Terms & Conditions',
                    type: LegalDocumentType.terms,
                  )));
                }),
                _buildProfileOption(Icons.help_outline_rounded, 'Help & Support', onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpSupportScreen()));
                }),
              ]),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () => _signOut(context),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: colors.sosRed.withValues(alpha: 0.08),
                    foregroundColor: colors.sosRed,
                    side: BorderSide(color: colors.sosRed.withValues(alpha: 0.3)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: Text(
                    'Sign Out',
                    style: AppTheme.font(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 80), // spacing for bottom nav bar padding
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionGroup(List<Widget> items) {
    final colors = context.colors;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.borderStrong.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            items[i],
            if (i < items.length - 1)
              Divider(height: 1, thickness: 1, indent: 48, color: colors.borderSubtle),
          ],
        ],
      ),
    );
  }

  Widget _buildProfileOption(IconData icon, String title, {VoidCallback? onTap}) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 20, color: colors.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: AppTheme.font(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}
