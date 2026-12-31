import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'review_ai_summary.dart';

/// 서버의 AI 후기 요약을 학부모 후기 탭 맨 위에 보여준다.
class KindergartenReviewSummary extends StatefulWidget {
  const KindergartenReviewSummary(this.code, {super.key});

  final String code;

  @override
  State<KindergartenReviewSummary> createState() =>
      _KindergartenReviewSummaryState();
}

class _KindergartenReviewSummaryState extends State<KindergartenReviewSummary> {
  static const _topics = {
    'facility': '시설 및 환경',
    'education': '교육 및 체험활동',
    'communication': '선생님과의 소통',
    'commute_safety': '등하원 및 안전',
    'care_vacation': '돌봄 및 방학',
  };

  late Future<Map<String, dynamic>?> _summary = _load();

  Future<Map<String, dynamic>?> _load() async => Supabase.instance.client
      .from('public_kindergarten_review_summaries')
      .select(['one_line_summary', ..._topics.keys].join(','))
      .eq('kindergarten_code', widget.code)
      .maybeSingle();

  @override
  void didUpdateWidget(covariant KindergartenReviewSummary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.code != oldWidget.code) _summary = _load();
  }

  String? _text(Object? value) {
    if (value is! String) return null;
    final text = value.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    key: ValueKey(widget.code),
    future: _summary,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      final row = snapshot.data;
      final summary = _text(row?['one_line_summary']);
      final data = row != null && summary != null
          ? ReviewAiSummaryData(
              paragraphs: [summary],
              topics: [
                for (final MapEntry(:key, :value) in _topics.entries)
                  if (_text(row[key]) case final detail?) (value, detail),
              ],
            )
          : showMockReviewAiSummary
          ? mockReviewAiSummary
          : null;
      return data == null ? const SizedBox.shrink() : ReviewAiSummaryView(data);
    },
  );
}
