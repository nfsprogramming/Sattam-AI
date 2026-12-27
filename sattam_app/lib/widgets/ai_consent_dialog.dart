import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';

const String aiProviderConsentKey = 'ai_provider_consent_v1';

/// Asks for explicit consent before the first message or document form is sent
/// to the backend and NVIDIA NIM. Returns true only if the user agrees.
Future<bool> ensureAiConsent(
  BuildContext context, {
  required String dataDescription,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(aiProviderConsentKey) == true) return true;
  if (!context.mounted) return false;

  final agreed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: dialogCtx.colors.surface,
      title: Text(
        'Send to AI Provider?',
        style: AppTheme.font(
          color: dialogCtx.colors.textPrimary,
          fontWeight: FontWeight.bold,
        ),
      ),
      content: Text(
        'To generate a reply, SattamAI sends $dataDescription through its backend server to an external third-party AI provider (see Privacy Policy for details).\n\n'
        'Please avoid sharing confidential or sensitive personal details you do not want processed externally. Do you consent to sending this content?',
        style: AppTheme.font(
          color: dialogCtx.colors.textMuted,
          fontSize: 14,
          height: 1.45,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogCtx, false),
          child: Text(
            'Cancel',
            style: AppTheme.font(color: dialogCtx.colors.textPrimary),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: dialogCtx.colors.primary,
          ),
          onPressed: () => Navigator.pop(dialogCtx, true),
          child: Text(
            'Agree & Send',
            style: AppTheme.font(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  if (agreed == true) {
    await prefs.setBool(aiProviderConsentKey, true);
    return true;
  }
  return false;
}
