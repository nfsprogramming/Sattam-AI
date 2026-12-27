import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/judgment_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_consent_dialog.dart';

class JudgmentParagraph {
  final int pageNum;
  final int paraNum;
  final String? docParaLabel;
  final String text;

  JudgmentParagraph({
    required this.pageNum,
    required this.paraNum,
    this.docParaLabel,
    required this.text,
  });

  factory JudgmentParagraph.fromJson(Map<String, dynamic> json) => JudgmentParagraph(
        pageNum: json['page_num'] as int,
        paraNum: json['para_num'] as int,
        docParaLabel: json['doc_para_label'] as String?,
        text: json['text'] as String,
      );

  Map<String, dynamic> toJson() => {
        'page_num': pageNum,
        'para_num': paraNum,
        'doc_para_label': docParaLabel,
        'text': text,
      };
}

class JudgmentCitation {
  final int pageNum;
  final int paraNum;
  final String? docParaLabel;
  final String quote;
  final bool verified;
  final String? originalText;
  final String? verifyNote;

  JudgmentCitation({
    required this.pageNum,
    required this.paraNum,
    this.docParaLabel,
    required this.quote,
    required this.verified,
    this.originalText,
    this.verifyNote,
  });

  factory JudgmentCitation.fromJson(Map<String, dynamic> json) => JudgmentCitation(
        pageNum: json['page_num'] as int? ?? 0,
        paraNum: json['para_num'] as int? ?? 0,
        docParaLabel: json['doc_para_label'] as String?,
        quote: json['quote']?.toString() ?? '',
        verified: json['verified'] == true,
        originalText: json['original_text'] as String?,
        verifyNote: json['verify_note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'page_num': pageNum,
        'para_num': paraNum,
        'doc_para_label': docParaLabel,
        'quote': quote,
        'verified': verified,
        'original_text': originalText,
        'verify_note': verifyNote,
      };
}

class JudgmentQaItem {
  final String? id;
  final String question;
  final String answer;
  final String status;
  final String speakerType;
  final List<JudgmentCitation> citations;
  final String? supportNote;
  final bool speakerMismatch;
  final Map<String, dynamic> coverage;
  final String disclaimer;
  bool isBookmarked;

  JudgmentQaItem({
    this.id,
    required this.question,
    required this.answer,
    required this.status,
    required this.speakerType,
    required this.citations,
    this.supportNote,
    this.speakerMismatch = false,
    required this.coverage,
    required this.disclaimer,
    this.isBookmarked = false,
  });
}

class JudgmentQaScreen extends StatefulWidget {
  const JudgmentQaScreen({super.key});

  @override
  State<JudgmentQaScreen> createState() => _JudgmentQaScreenState();
}

class _JudgmentQaScreenState extends State<JudgmentQaScreen> with SingleTickerProviderStateMixin {
  static const int _maxBytes = 10 * 1024 * 1024;
  static const String _apiBase = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'https://sattam-ai-qr4d.onrender.com',
  );
  static const String _defaultDisclaimer =
      'Later appeals, reviews, modifications, or overruling were not checked. Do not assume this judgment is still good law.';

  late final TabController _tabs = TabController(length: 3, vsync: this);
  final TextEditingController _questionCtrl = TextEditingController();

  bool _isExtracting = false;
  bool _isOverviewLoading = false;
  bool _isAsking = false;
  String? _error;
  String? _fileName;
  String? _judgmentId;
  bool _isBookmarked = false;
  int _pageCount = 0;
  int _paragraphCount = 0;
  List<JudgmentParagraph> _paragraphs = [];
  Map<String, dynamic>? _overview;
  final List<JudgmentQaItem> _qaItems = [];

  @override
  void dispose() {
    _tabs.dispose();
    _questionCtrl.dispose();
    super.dispose();
  }

  String? _authToken() => SupabaseService.client.auth.currentSession?.accessToken;

  Future<void> _pickAndExtract() async {
    setState(() => _error = null);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    final path = picked.path;
    if (path == null) {
      setState(() => _error = 'Could not read the selected file.');
      return;
    }

    final file = File(path);
    if (await file.length() > _maxBytes) {
      setState(() => _error = 'PDF exceeds the 10 MB size limit.');
      return;
    }
    final token = _authToken();
    if (token == null) {
      setState(() => _error = 'Please sign in before uploading a judgment PDF.');
      return;
    }

    setState(() {
      _isExtracting = true;
      _fileName = picked.name;
      _paragraphs = [];
      _overview = null;
      _qaItems.clear();
    });

    try {
      final bytes = await file.readAsBytes();
      final resp = await http
          .post(
            Uri.parse('$_apiBase/judgments/extract'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'base64_pdf': base64Encode(bytes)}),
          )
          .timeout(const Duration(seconds: 60));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final rawList = (data['paragraphs'] as List?) ?? [];
        final parsedParas = rawList
            .map((e) => JudgmentParagraph.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        String? savedId;
        String? saveWarning;
        try {
          final saved = await JudgmentService.saveJudgment(
            file: file,
            title: picked.name,
            pageCount: data['page_count'] as int? ?? 0,
            paragraphCount: data['paragraph_count'] as int? ?? parsedParas.length,
            charCount: data['char_count'] as int? ?? 0,
            paragraphs: parsedParas.map((p) => p.toJson()).toList(),
          );
          savedId = saved['id']?.toString();
        } catch (_) {
          saveWarning = 'Extracted locally, but could not save to your private library. Bookmarks will be unavailable until saved.';
        }
        if (!mounted) return;
        setState(() {
          _judgmentId = savedId;
          _isBookmarked = false;
          _pageCount = data['page_count'] as int? ?? 0;
          _paragraphCount = data['paragraph_count'] as int? ?? 0;
          _paragraphs = parsedParas;
          _error = saveWarning;
          _isExtracting = false;
        });
        return;
      }

      String message = 'Could not process this PDF. Please try another file.';
      try {
        final body = jsonDecode(resp.body) as Map<String, dynamic>;
        final detail = body['detail'];
        if (detail is Map && detail['message'] is String) {
          message = detail['message'] as String;
        } else if (detail is String && detail.isNotEmpty) {
          message = detail;
        }
      } catch (_) {}
      if (mounted) {
        setState(() {
          _error = message;
          _isExtracting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Network error while extracting PDF. Please try again.';
          _isExtracting = false;
        });
      }
    }
  }

  Future<void> _generateOverview() async {
    if (_paragraphs.isEmpty || _isOverviewLoading) return;
    final ok = await ensureAiConsent(
      context,
      dataDescription: 'the extracted text of this judgment PDF',
    );
    if (!ok || !mounted) return;

    final token = _authToken();
    if (token == null) return;

    setState(() {
      _isOverviewLoading = true;
      _error = null;
    });
    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBase/judgments/overview'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'paragraphs': _paragraphs.map((p) => p.toJson()).toList()}),
          )
          .timeout(const Duration(seconds: 180));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        if (_judgmentId != null) {
          try {
            await JudgmentService.saveOverview(_judgmentId!, data);
          } catch (_) {}
        }
        if (!mounted) return;
        setState(() {
          _overview = data;
          _isOverviewLoading = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _error = 'Could not generate overview. Please try again.';
          _isOverviewLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Network error while generating overview. Please try again.';
        _isOverviewLoading = false;
      });
    }
  }

  Future<void> _askQuestion() async {
    final q = _questionCtrl.text.trim();
    if (q.length < 2 || _paragraphs.isEmpty || _isAsking) return;
    final ok = await ensureAiConsent(
      context,
      dataDescription: 'your question and relevant passages from this judgment PDF',
    );
    if (!ok || !mounted) return;

    final token = _authToken();
    if (token == null) return;

    setState(() {
      _isAsking = true;
      _error = null;
    });
    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBase/judgments/ask'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'question': q,
              'paragraphs': _paragraphs.map((p) => p.toJson()).toList(),
            }),
          )
          .timeout(const Duration(seconds: 90));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final support = (data['support_check'] as Map?) ?? {};
        final cites = ((data['citations'] as List?) ?? [])
            .map((e) => JudgmentCitation.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        final cov = Map<String, dynamic>.from((data['coverage'] as Map?) ?? {});
        String? qaId;
        if (_judgmentId != null) {
          try {
            final saved = await JudgmentService.saveQa(
              judgmentId: _judgmentId!,
              question: q,
              answer: data['answer']?.toString() ?? '',
              status: data['status']?.toString() ?? 'uncertain',
              speakerType: data['speaker_type']?.toString() ?? 'unknown',
              citations: cites.map((c) => c.toJson()).toList(),
              coverage: cov,
            );
            qaId = saved['id']?.toString();
          } catch (_) {}
        }
        if (!mounted) return;
        setState(() {
          _qaItems.insert(
            0,
            JudgmentQaItem(
              id: qaId,
              question: q,
              answer: data['answer']?.toString() ?? '',
              status: data['status']?.toString() ?? 'uncertain',
              speakerType: data['speaker_type']?.toString() ?? 'unknown',
              citations: cites,
              supportNote: support['note']?.toString(),
              speakerMismatch: support['speaker_mismatch'] == true,
              coverage: cov,
              disclaimer: data['disclaimer']?.toString() ?? _defaultDisclaimer,
            ),
          );
          _questionCtrl.clear();
          _isAsking = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _error = 'Could not answer that question right now. Please try again.';
          _isAsking = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Network error while asking AI. Please try again.';
        _isAsking = false;
      });
    }
  }

  void _showCitationSheet(JudgmentCitation cite) {
    final original = cite.originalText ??
        _paragraphs
            .where((p) => p.pageNum == cite.pageNum && p.paraNum == cite.paraNum)
            .map((p) => p.text)
            .firstOrNull ??
        'Original paragraph not available.';
    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Page ${cite.pageNum} • Para ${cite.paraNum}'
                  '${cite.docParaLabel != null ? ' (doc ${cite.docParaLabel})' : ''}',
                  style: AppTheme.font(
                    color: ctx.colors.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  cite.verified
                      ? 'Verified verbatim in PDF'
                      : 'Unverified quote — check carefully against original text',
                  style: AppTheme.font(
                    color: cite.verified ? Colors.green.shade700 : ctx.colors.sosRed,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (cite.quote.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Quoted passage:', style: AppTheme.font(color: ctx.colors.textMuted, fontSize: 12)),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: ctx.colors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('“${cite.quote}”', style: AppTheme.font(color: ctx.colors.textPrimary, fontSize: 13.5, height: 1.4)),
                  ),
                ],
                const SizedBox(height: 14),
                Text('Original paragraph:', style: AppTheme.font(color: ctx.colors.textMuted, fontSize: 12)),
                const SizedBox(height: 4),
                Text(original, style: AppTheme.font(color: ctx.colors.textPrimary, fontSize: 14, height: 1.5)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _speakerLabel(String s) => switch (s) {
        'court_finding' => "Court's finding",
        'petitioner_argument' => 'Petitioner argument',
        'respondent_argument' => 'Respondent argument',
        'quoted_case' => 'Quoted earlier case',
        'dissent' => 'Dissenting opinion',
        'concurrence' => 'Concurring opinion',
        'mixed' => 'Mixed sources',
        _ => 'Unknown attribution',
      };

  Widget _coverageBanner(Map<String, dynamic> cov) {
    final complete = cov['complete'] == true;
    final unread = ((cov['unread_ranges'] as List?) ?? []).map((e) => e.toString()).toList();
    if (complete) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amber.shade700.withValues(alpha: 0.5)),
      ),
      child: Text(
        'Partial read: ${cov['pages_read'] ?? '?'}/${cov['total_pages'] ?? '?'} pages included'
        '${unread.isNotEmpty ? ' (not read: pages ${unread.join(', ')})' : ''}.',
        style: AppTheme.font(color: context.colors.textPrimary, fontSize: 12.5),
      ),
    );
  }

  Widget _disclaimerBanner(String text) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainer,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.colors.borderSubtle),
        ),
        child: Text(
          text,
          style: AppTheme.font(color: context.colors.textMuted, fontSize: 12, height: 1.35),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bgBase,
      appBar: AppBar(
        backgroundColor: AppTheme.burgundy,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.ivory),
        title: Text(
          'Ask AI About a Judgment',
          style: AppTheme.font(color: AppTheme.ivory, fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_judgmentId != null)
            IconButton(
              icon: Icon(
                _isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                color: _isBookmarked ? AppTheme.gold : AppTheme.ivory,
              ),
              tooltip: _isBookmarked ? 'Remove bookmark' : 'Bookmark judgment',
              onPressed: () async {
                final next = !_isBookmarked;
                try {
                  await JudgmentService.setJudgmentBookmark(_judgmentId!, next);
                  if (mounted) setState(() => _isBookmarked = next);
                } catch (_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not update bookmark. Please try again.')),
                    );
                  }
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.bookmarks_outlined, color: AppTheme.ivory),
            tooltip: 'Saved judgments & bookmarks',
            onPressed: _openSavedSheet,
          ),
        ],
        bottom: _paragraphs.isEmpty
            ? null
            : TabBar(
                controller: _tabs,
                labelColor: AppTheme.ivory,
                unselectedLabelColor: AppTheme.ivory.withValues(alpha: 0.65),
                indicatorColor: AppTheme.gold,
                tabs: const [
                  Tab(text: 'Overview'),
                  Tab(text: 'Ask AI'),
                  Tab(text: 'Text'),
                ],
              ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: context.colors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.colors.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _paragraphs.isEmpty
                                ? 'Upload a text-based judgment PDF (max 10 MB, 150 pages, no OCR).'
                                : '${_fileName ?? 'Judgment'} • $_pageCount p. • $_paragraphCount paras',
                            style: AppTheme.font(color: context.colors.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: context.colors.primary),
                          onPressed: _isExtracting ? null : _pickAndExtract,
                          child: Text(
                            _isExtracting ? 'Reading…' : (_paragraphs.isEmpty ? 'Choose PDF' : 'Replace'),
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: AppTheme.font(color: context.colors.sosRed, fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
            ),
            if (_paragraphs.isNotEmpty)
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _buildOverviewTab(),
                    _buildAskTab(),
                    _buildTextTab(),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    if (_overview == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _disclaimerBanner(_defaultDisclaimer),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: context.colors.primary),
                onPressed: _isOverviewLoading ? null : _generateOverview,
                icon: const Icon(Icons.summarize_outlined, color: Colors.white),
                label: Text(
                  _isOverviewLoading ? 'Generating overview…' : 'Generate Overview',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final ov = _overview!;
    final cov = Map<String, dynamic>.from((ov['coverage'] as Map?) ?? {});
    final issues = ((ov['issues'] as List?) ?? []).map((e) => e.toString()).join('\n• ');

    Widget card(String label, String value) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.colors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTheme.font(color: context.colors.primary, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(value, style: AppTheme.font(color: context.colors.textPrimary, fontSize: 13.5, height: 1.45)),
            ],
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _disclaimerBanner(ov['disclaimer']?.toString() ?? _defaultDisclaimer),
        _coverageBanner(cov),
        card('Court', ov['court']?.toString() ?? 'not found'),
        card('Date', ov['date']?.toString() ?? 'not found'),
        card('Parties', ov['parties']?.toString() ?? 'not found'),
        card('Issues', issues.isNotEmpty ? '• $issues' : 'not found'),
        card("Decision (Majority / Court Order)", ov['decision']?.toString() ?? 'not found'),
        card('Reasoning', ov['reasoning']?.toString() ?? 'not found'),
        card("Parties' Arguments", ov['party_arguments']?.toString() ?? 'not found'),
        card('Dissent / Concurrence', ov['dissent_or_concurrence']?.toString() ?? 'not found'),
      ],
    );
  }

  Widget _buildAskTab() {
    return Column(
      children: [
        Expanded(
          child: _qaItems.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Ask a question about this judgment. Every cited quote is verified verbatim against the PDF.',
                      textAlign: TextAlign.center,
                      style: AppTheme.font(color: context.colors.textMuted, fontSize: 13.5),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _qaItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final item = _qaItems[i];
                    final statusColor = switch (item.status) {
                      'answered' => Colors.green.shade700,
                      'not_in_document' => context.colors.textMuted,
                      _ => Colors.orange.shade800,
                    };
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: context.colors.borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(item.question, style: AppTheme.font(color: context.colors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
                              ),
                              if (item.id != null) ...[
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    item.isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                                    color: item.isBookmarked ? context.colors.primary : context.colors.textMuted,
                                    size: 20,
                                  ),
                                  tooltip: item.isBookmarked ? 'Remove bookmark' : 'Bookmark answer',
                                  onPressed: () async {
                                    final next = !item.isBookmarked;
                                    try {
                                      await JudgmentService.setAnswerBookmark(item.id!, next);
                                      if (mounted) setState(() => item.isBookmarked = next);
                                    } catch (_) {}
                                  },
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.delete_outline_rounded, color: context.colors.sosRed, size: 20),
                                  tooltip: 'Delete answer',
                                  onPressed: () => _confirmDeleteQa(item),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(item.status, style: TextStyle(fontSize: 11, color: statusColor, fontWeight: FontWeight.w700)),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(_speakerLabel(item.speakerType), style: const TextStyle(fontSize: 11)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(item.answer, style: AppTheme.font(color: context.colors.textPrimary, fontSize: 13.5, height: 1.45)),
                          if (item.speakerMismatch || (item.status == 'uncertain' && (item.supportNote ?? '').isNotEmpty)) ...[
                            const SizedBox(height: 8),
                            Text(
                              item.speakerMismatch
                                  ? 'Warning: citation attribution may not match the claimed speaker. ${item.supportNote ?? ''}'
                                  : 'Uncertainty note: ${item.supportNote}',
                              style: AppTheme.font(color: Colors.orange.shade900, fontSize: 12),
                            ),
                          ],
                          if (item.citations.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: item.citations
                                  .map((c) => ActionChip(
                                        avatar: Icon(
                                          c.verified ? Icons.verified_outlined : Icons.warning_amber_rounded,
                                          size: 16,
                                          color: c.verified ? Colors.green.shade700 : context.colors.sosRed,
                                        ),
                                        label: Text('Page ${c.pageNum}, Para ${c.paraNum}', style: const TextStyle(fontSize: 12)),
                                        onPressed: () => _showCitationSheet(c),
                                      ))
                                  .toList(),
                            ),
                          ],
                          const SizedBox(height: 8),
                          _coverageBanner(item.coverage),
                          Text(item.disclaimer, style: AppTheme.font(color: context.colors.textMuted, fontSize: 11)),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _questionCtrl,
                  style: TextStyle(color: context.colors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Ask about issues, holding, dissent…',
                    hintStyle: TextStyle(color: context.colors.textMuted),
                    filled: true,
                    fillColor: context.colors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: context.colors.borderSubtle),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: context.colors.primary),
                onPressed: _isAsking ? null : _askQuestion,
                icon: _isAsking
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded, color: Colors.white),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteQa(JudgmentQaItem item) async {
    if (item.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.colors.surface,
        title: Text('Delete Answer?', style: AppTheme.font(color: ctx.colors.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('This removes the saved answer and its bookmark.', style: AppTheme.font(color: ctx.colors.textMuted)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: ctx.colors.sosRed, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await JudgmentService.deleteQa(item.id!);
      if (mounted) setState(() => _qaItems.remove(item));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete answer. Please try again.')),
        );
      }
    }
  }

  Future<void> _openSavedJudgment(Map<String, dynamic> j) async {
    final id = j['id'].toString();
    setState(() {
      _isExtracting = true;
      _error = null;
    });
    try {
      final rawParas = await JudgmentService.getParagraphs(id);
      final rawQa = await JudgmentService.getQaHistory(id);
      if (!mounted) return;
      setState(() {
        _judgmentId = id;
        _fileName = j['title']?.toString();
        _isBookmarked = j['is_bookmarked'] == true;
        _pageCount = j['page_count'] as int? ?? 0;
        _paragraphCount = j['paragraph_count'] as int? ?? rawParas.length;
        _overview = j['overview_json'] is Map ? Map<String, dynamic>.from(j['overview_json'] as Map) : null;
        _paragraphs = rawParas.map(JudgmentParagraph.fromJson).toList();
        _qaItems
          ..clear()
          ..addAll(rawQa.map((q) {
            final cites = ((q['citations_json'] as List?) ?? [])
                .map((e) => JudgmentCitation.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();
            return JudgmentQaItem(
              id: q['id']?.toString(),
              question: q['question']?.toString() ?? '',
              answer: q['answer']?.toString() ?? '',
              status: q['status']?.toString() ?? 'uncertain',
              speakerType: q['speaker_type']?.toString() ?? 'unknown',
              citations: cites,
              coverage: Map<String, dynamic>.from((q['coverage_json'] as Map?) ?? {}),
              disclaimer: _defaultDisclaimer,
              isBookmarked: q['is_bookmarked'] == true,
            );
          }));
        _isExtracting = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not load saved judgment.';
          _isExtracting = false;
        });
      }
    }
  }

  void _openSavedSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.colors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetCtx) => DefaultTabController(
        length: 2,
        child: SizedBox(
          height: MediaQuery.of(sheetCtx).size.height * 0.72,
          child: Column(
            children: [
              TabBar(
                labelColor: sheetCtx.colors.primary,
                tabs: const [
                  Tab(text: 'Judgments'),
                  Tab(text: 'Bookmarked Answers'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: JudgmentService.listJudgments(),
                      builder: (ctx, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final items = snap.data ?? [];
                        if (items.isEmpty) {
                          return const Center(child: Text('No saved judgments yet.'));
                        }
                        return ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final j = items[i];
                            final id = j['id'].toString();
                            final path = j['storage_path']?.toString() ?? '';
                            final bm = j['is_bookmarked'] == true;
                            return ListTile(
                              leading: Icon(bm ? Icons.bookmark_rounded : Icons.picture_as_pdf_outlined, color: ctx.colors.primary),
                              title: Text(j['title']?.toString() ?? 'Judgment', maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${j['page_count']} pages • ${j['paragraph_count']} paragraphs'),
                              onTap: () {
                                Navigator.pop(sheetCtx);
                                _openSavedJudgment(j);
                              },
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: ctx.colors.sosRed),
                                tooltip: 'Delete judgment',
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: ctx,
                                    builder: (dCtx) => AlertDialog(
                                      title: const Text('Delete Judgment?'),
                                      content: const Text('This removes the PDF file, extracted paragraphs, answers, and bookmarks.'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
                                        TextButton(
                                          onPressed: () => Navigator.pop(dCtx, true),
                                          child: Text('Delete', style: TextStyle(color: dCtx.colors.sosRed)),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok != true) return;
                                  final deleted = await JudgmentService.deleteJudgment(judgmentId: id, storagePath: path);
                                  if (!mounted) return;
                                  if (deleted) {
                                    if (_judgmentId == id) {
                                      setState(() {
                                        _judgmentId = null;
                                        _isBookmarked = false;
                                        _paragraphs = [];
                                        _overview = null;
                                        _qaItems.clear();
                                      });
                                    }
                                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Could not remove the stored PDF. Please retry deletion.')),
                                    );
                                  }
                                },
                              ),
                            );
                          },
                        );
                      },
                    ),
                    FutureBuilder<List<Map<String, dynamic>>>(
                      future: JudgmentService.listBookmarkedAnswers(),
                      builder: (ctx, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final items = snap.data ?? [];
                        if (items.isEmpty) {
                          return const Center(child: Text('No bookmarked answers yet.'));
                        }
                        return ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final q = items[i];
                            final title = (q['judgments'] is Map) ? q['judgments']['title']?.toString() ?? 'Judgment' : 'Judgment';
                            return ListTile(
                              title: Text(q['question']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('$title — ${q['answer'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline_rounded, color: ctx.colors.sosRed),
                                tooltip: 'Delete answer',
                                onPressed: () async {
                                  await JudgmentService.deleteQa(q['id'].toString());
                                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                                },
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextTab() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _paragraphs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final p = _paragraphs[i];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.colors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Page ${p.pageNum} • Para ${p.paraNum}'
                '${p.docParaLabel != null ? ' (doc ${p.docParaLabel})' : ''}',
                style: AppTheme.font(color: context.colors.primary, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(p.text, style: AppTheme.font(color: context.colors.textPrimary, fontSize: 13.5, height: 1.45)),
            ],
          ),
        );
      },
    );
  }
}
