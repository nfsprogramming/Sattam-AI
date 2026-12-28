import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum LegalDocumentType { privacy, terms }

class LegalDocumentScreen extends StatelessWidget {
  final String title;
  final LegalDocumentType type;

  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.type,
  });

  @override
  Widget build(BuildContext context) {
    final content = type == LegalDocumentType.privacy 
        ? _getPrivacyPolicy() 
        : _getTermsAndConditions();

    return Scaffold(
      backgroundColor: context.colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        elevation: 0,
        title: Text(
          title,
          style: AppTheme.font(
            color: AppTheme.ivory,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppTheme.ivory),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Text(
            content,
            style: AppTheme.font(
              color: context.colors.textOnSurface,
              fontSize: 16,
              height: 1.6,
            ),
          ),
        ),
      ),
    );
  }

  String _getPrivacyPolicy() {
    return '''Privacy Policy

Last Updated: December 2026

1. What Data SattamAI Stores
• Account & Profile: Email address, sign-in provider details, name, and account role (stored in Supabase Auth and PostgreSQL).
• Cases & Consultations: Case titles, status, descriptions, next hearing dates, and consultation request slots (stored in Supabase PostgreSQL).
• Chats: Chat titles and message text stored in plain text in Supabase PostgreSQL (chat_sessions and messages) so you can view your history.
• Evidence Locker: Uploaded file metadata (name, size, type, category, storage path) in Supabase PostgreSQL, and the files themselves in a private Supabase Storage bucket (evidence_files). Files are opened using temporary 1-hour signed URLs.
• Judgment Q&A: Uploaded judgment PDFs are stored in a separate private Supabase Storage bucket (judgment_files). Extracted numbered paragraphs, overviews, Q&A answers, citations, and bookmarks are stored in Supabase PostgreSQL (judgments, judgment_paragraphs, judgment_qa).
• On Your Device: Language preference, onboarding status, AI-consent choice, Evidence Locker biometric toggle, failed-attempt lockout time, and a salted SHA-256 hash of your Evidence Locker PIN (stored in SharedPreferences). Generated legal PDFs are saved temporarily in the app cache directory.

2. Third-Party Services That Receive Your Data
• Supabase (database, authentication, and private file storage): Stores your account, profile, cases, chats, notifications, consultation requests, lawyer applications, and uploaded evidence files.
• Backend Host (Render, sattam-ai-qr4d.onrender.com, or a self-hosted server): Receives your chat messages, up to 50 recent messages in the active chat, optional brief notes from up to 5 of your previous chats (when "Remember Previous Chats" is enabled in Settings), optional attached images (JPEG/PNG/WEBP, up to 5 MB), legal PDF form fields (name, address, against, description), and your Supabase session token to verify sign-in. Temporary generated PDFs are deleted on the server after the response is sent.
• NVIDIA NIM (integrate.api.nvidia.com): Receives your chat question, retrieved Indian statute snippets, up to 20 recent chat messages (plus brief notes from earlier user messages in long chats and up to 5 previous chats if enabled in Settings), optional attached image, non-English queries for translation, extracted judgment text and questions for Judgment Q&A (including automated quote-support verification), and legal PDF form fields to generate responses. NVIDIA's retention and model-improvement practices depend on the NVIDIA API plan in use. Free/trial API keys are governed by NVIDIA's API Trial Terms of Service, which allow de-identified data to be used to improve NVIDIA products and AI models and prohibit uploading confidential or sensitive personal data. Avoid entering sensitive personal details you do not want processed by an external AI provider.
• Google (google_sign_in and google_fonts): Used for optional Google Sign-In authentication and fetching fonts over the internet (exposing standard network metadata such as IP address).

SattamAI does not include analytics or crash-reporting SDKs and does not use your chats or evidence files to train its own models.

3. Access, Privacy & Security
• Your chats, cases, notifications, consultations, and evidence files are private by default and enforced by Supabase Row Level Security (RLS) and private Storage rules. Other users cannot read your data. Verified lawyers can view a case's details (title, status, next hearing, and description) only if you explicitly assign and allow sharing for that case, and lose access immediately when you revoke it. Lawyers cannot read your chats, evidence, or judgments.
• Storage relies on HTTPS/TLS in transit and provider-managed storage at rest. The Evidence Locker PIN and fingerprint check are local app-lock controls on your device — they are not end-to-end encryption.
• Who on our team can access chats: In-app admin accounts can only verify or reject lawyer applications and cannot read users' chats, cases, evidence, or judgments. Platform-level access via the Supabase project dashboard or server-side service role key is held by authorized project administrators (used for operations and account deletion).

4. Your Controls & Data Deletion
• Before your first chat message or legal PDF request is sent to the AI provider, SattamAI asks for your consent.
• SattamAI does not send emails, messages, or share your content externally without your confirmation.
• Delete a chat: Open the Chats drawer in AI Chat and tap the delete icon on any conversation (deletes all messages in that chat).
• Delete a case: Open My Cases and tap the delete icon on any case.
• Delete an evidence file: Open the file in Evidence Locker and delete it (removes the stored file and metadata).
• Delete a judgment or bookmarked answer: Open Ask AI About a Judgment → Saved to delete a judgment (removes its PDF file, extracted paragraphs, answers, and bookmarks) or delete/unbookmark individual answers.
• Delete your account: Go to Profile → Settings → Delete Account to permanently delete your account, stored evidence and judgment files, and associated database records, or submit a request via the web deletion request page.

5. Contact Us
If you have questions about privacy or want to request account deletion, contact us at support.sattam.ai@gmail.com.
''';
  }

  String _getTermsAndConditions() {
    return '''Terms and Conditions

Last Updated: July 2026

1. Acceptance of Terms
By accessing and using SattamAI ("the App"), you accept and agree to be bound by the terms and provision of this agreement.

2. Description of Service
SattamAI is an AI-powered legal platform designed to bridge the gap between citizens and the legal system in Tamil Nadu. We provide informational legal AI summaries and tools for storing personal evidence. 

3. No Legal Advice
The content provided by the SattamAI chatbot is for informational purposes only and does NOT constitute professional legal advice. Always consult a verified, licensed attorney for legal counsel. SattamAI is not liable for any actions taken based on AI-generated information.

4. User Conduct
You agree to use the Evidence Locker and platform only for lawful purposes. Uploading illegal, defamatory, or malicious content is strictly prohibited and will result in immediate account termination.

5. Lawyer Verification
Lawyers registered on the platform are independently verified against Bar Council records. However, SattamAI does not guarantee the outcome of any legal representation resulting from connections made on this platform.

6. Modifications
SattamAI reserves the right to modify these terms at any time. Your continued use of the App following any changes indicates your acceptance of the new terms.
''';
  }
}
