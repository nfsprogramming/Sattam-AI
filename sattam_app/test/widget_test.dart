import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sattam_app/theme/app_theme.dart';
import 'package:sattam_app/models/user_case.dart';
import 'package:sattam_app/screens/judgment_qa_screen.dart';

void main() {
  testWidgets('SattamAI theme smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(
          body: Center(
            child: Text('SattamAI'),
          ),
        ),
      ),
    );
    expect(find.text('SattamAI'), findsOneWidget);
  });

  test('UserCase reads and serializes next_hearing column', () {
    final c = UserCase.fromJson({
      'id': 'c1',
      'user_id': 'u1',
      'title': 'Property Dispute',
      'status': 'Pending',
      'next_hearing': '2026-12-30',
      'created_at': '2026-12-01T00:00:00Z',
    });
    expect(c.nextHearingDate, DateTime(2026, 12, 30));
    expect(c.toJson()['next_hearing'], '2026-12-30');
    expect(c.toJson().containsKey('next_hearing_date'), isFalse);
  });

  test('JudgmentParagraph and JudgmentCitation round-trip JSON cleanly', () {
    final p = JudgmentParagraph.fromJson({
      'page_num': 3,
      'para_num': 7,
      'doc_para_label': '12.',
      'text': 'The appeal is allowed.',
    });
    expect(p.toJson(), {
      'page_num': 3,
      'para_num': 7,
      'doc_para_label': '12.',
      'text': 'The appeal is allowed.',
    });

    final cite = JudgmentCitation.fromJson({
      'page_num': 3,
      'para_num': 7,
      'doc_para_label': '12.',
      'quote': 'appeal is allowed',
      'verified': true,
      'original_text': 'The appeal is allowed.',
      'verify_note': 'exact match',
    });
    expect(cite.toJson(), {
      'page_num': 3,
      'para_num': 7,
      'doc_para_label': '12.',
      'quote': 'appeal is allowed',
      'verified': true,
      'original_text': 'The appeal is allowed.',
      'verify_note': 'exact match',
    });
    expect(JudgmentCitation.fromJson({}).verified, isFalse);
  });
}
