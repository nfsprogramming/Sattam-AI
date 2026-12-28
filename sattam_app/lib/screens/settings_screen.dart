import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../services/supabase_service.dart';
import 'login_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _crossChatMemoryEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _crossChatMemoryEnabled = prefs.getBool(SupabaseService.crossChatMemoryPrefKey) ?? true;
    });
  }

  Future<void> _setCrossChatMemory(bool value) async {
    setState(() => _crossChatMemoryEnabled = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(SupabaseService.crossChatMemoryPrefKey, value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        elevation: 0,
        title: Text(
          'Settings',
          style: AppTheme.font(
            color: AppTheme.ivory,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppTheme.ivory),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _buildSectionHeader('Preferences'),
            const SizedBox(height: 16),
            _buildSwitchTile(
              title: 'Push Notifications',
              subtitle: 'Receive updates on your case',
              icon: Icons.notifications_active_rounded,
              value: _notificationsEnabled,
              onChanged: (val) => setState(() => _notificationsEnabled = val),
            ),
            const SizedBox(height: 12),
            _buildSwitchTile(
              title: 'Remember Previous Chats',
              subtitle: 'Carry brief context from your past chats into new ones',
              icon: Icons.memory_rounded,
              value: _crossChatMemoryEnabled,
              onChanged: _setCrossChatMemory,
            ),
            const SizedBox(height: 12),
            _buildActionTile(
              title: 'Language',
              subtitle: _getLanguageName(appLocale.value.languageCode),
              icon: Icons.language_rounded,
              onTap: () => showLanguagePicker(context, onChanged: () => setState(() {})),
            ),
            
            const SizedBox(height: 40),
            _buildSectionHeader('Account Management'),
            const SizedBox(height: 16),
            _buildActionTile(
              title: 'Change Password',
              subtitle: 'Send a password reset link to your email',
              icon: Icons.lock_reset_rounded,
              onTap: () => _handleChangePassword(context),
            ),
            const SizedBox(height: 12),
            _buildActionTile(
              title: 'Delete Account',
              subtitle: 'Permanently delete all your data',
              icon: Icons.delete_forever_rounded,
              isDestructive: true,
              onTap: () => _showDeleteConfirmation(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: AppTheme.font(
        color: context.colors.textPrimary,
        fontSize: 18,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.colors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(icon, color: context.colors.primary, size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTheme.font(
                    color: context.colors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  subtitle,
                  style: AppTheme.font(
                    color: context.colors.textMuted,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: context.colors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final color = isDestructive ? context.colors.sosRed : context.colors.primary;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDestructive ? context.colors.sosRed.withValues(alpha: 0.3) : context.colors.borderSubtle,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.font(
                      color: isDestructive ? context.colors.sosRed : context.colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTheme.font(
                      color: context.colors.textMuted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: context.colors.textMuted),
          ],
        ),
      ),
    );
  }

  Future<void> _handleChangePassword(BuildContext context) async {
    final email = SupabaseService.client.auth.currentUser?.email;
    if (email == null || email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No email address found for this account.')),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: dialogCtx.colors.surface,
        title: Text('Reset Password?', style: AppTheme.font(color: dialogCtx.colors.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'Send a password reset email to $email?',
          style: AppTheme.font(color: dialogCtx.colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: Text('Cancel', style: AppTheme.font(color: dialogCtx.colors.textPrimary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text('Send Email', style: AppTheme.font(color: dialogCtx.colors.primary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await SupabaseService.sendPasswordResetEmail(email);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Password reset email sent to $email.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not send password reset email. Please try again.')),
        );
      }
    }
  }

  void _showDeleteConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: dialogCtx.colors.surface,
        title: Text('Delete Account?', style: AppTheme.font(color: dialogCtx.colors.textPrimary, fontWeight: FontWeight.bold)),
        content: Text(
          'This permanently deletes your account, profile, cases, chats, notifications, consultations, '
          'and all uploaded Evidence Locker files. This action cannot be undone.',
          style: AppTheme.font(color: dialogCtx.colors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('Cancel', style: AppTheme.font(color: dialogCtx.colors.textPrimary)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              final res = await SupabaseService.deleteAccount();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message)));
              if (res.ok) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (_) => false,
                );
              }
            },
            child: Text('Delete', style: AppTheme.font(color: dialogCtx.colors.sosRed, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  String _getLanguageName(String code) {
    switch (code) {
      case 'en': return 'English';
      case 'ta': return 'தமிழ் (Tamil)';
      case 'hi': return 'हिन्दी (Hindi)';
      case 'bn': return 'বাংলা (Bengali)';
      case 'te': return 'తెలుగు (Telugu)';
      case 'mr': return 'मराठी (Marathi)';
      default: return 'English';
    }
  }
}

Future<void> showLanguagePicker(BuildContext context, {VoidCallback? onChanged}) {
  final languages = [
    {'code': 'en', 'name': 'English'},
    {'code': 'ta', 'name': 'தமிழ் (Tamil)'},
    {'code': 'hi', 'name': 'हिन्दी (Hindi)'},
    {'code': 'bn', 'name': 'বাংলা (Bengali)'},
    {'code': 'te', 'name': 'తెలుగు (Telugu)'},
    {'code': 'mr', 'name': 'मराठी (Marathi)'},
  ];

  return showModalBottomSheet(
    context: context,
    backgroundColor: context.colors.bgBase,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.colors.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Select Language',
                style: AppTheme.font(
                  color: context.colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              ...languages.map((lang) {
                final isSelected = appLocale.value.languageCode == lang['code'];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    lang['name']!,
                    style: AppTheme.font(
                      color: isSelected ? context.colors.primary : context.colors.textPrimary,
                      fontSize: 15,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  trailing: isSelected
                      ? Icon(Icons.check_circle_rounded, color: context.colors.primary)
                      : null,
                  onTap: () async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setString('languageCode', lang['code']!);
                    appLocale.value = Locale(lang['code']!, '');
                    onChanged?.call();
                    if (context.mounted) Navigator.pop(context);
                  },
                );
              }),
            ],
          ),
        ),
      );
    },
  );
}
