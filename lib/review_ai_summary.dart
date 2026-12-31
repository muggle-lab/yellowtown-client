import 'package:flutter/material.dart';

import 'app_env.dart';

/// 온라인에 올라온 후기를 노랑이(AI)가 모아 정리한 요약.
class ReviewAiSummaryData {
  const ReviewAiSummaryData({required this.paragraphs, this.topics = const []});

  final List<String> paragraphs;

  /// 주제 이름과 그 주제의 요약. 예: ('시설 및 환경', '...')
  final List<(String, String)> topics;
}

/// 서버 요약이 없는 유치원에서 개발 빌드에만 보여주는 예시 요약.
const mockReviewAiSummary = ReviewAiSummaryData(
  paragraphs: [
    '꿈길유치원은 실내놀이터, 도서관, 강당이 있어 아이가 뛰어놀기 좋았다는 말이 많았어요. 한 부모는 어린이집보다 아이가 더 좋아했다며 자유놀이가 많아 만족했다고 했고, 표정이 밝아졌다고도 전했어요.',
    '다만 담임에 따라 바깥놀이나 자유놀이의 분위기가 달라질 수 있다는 말도 있었어요. 학습형 프로그램은 적지만 놀이와 신체활동 중심이라, 아이 성향에 따라 만족도가 갈린다는 느낌이었어요.',
  ],
);

/// 서버 요약이 없을 때 예시 요약을 보여줄지. 운영 빌드에서는 꺼져 있고, 다른 화면을 검증하는 테스트는 끌 수 있다.
bool showMockReviewAiSummary = !isProd;

/// 학부모 후기 탭 맨 위에 놓는 AI 요약(D 시안).
class ReviewAiSummaryView extends StatelessWidget {
  const ReviewAiSummaryView(this.data, {super.key});
  final ReviewAiSummaryData data;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final body = TextStyle(
      fontSize: 16,
      height: 1.6,
      color: colors.brightness == Brightness.light
          ? Colors.black
          : colors.onSurface,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ReviewSectionTitle('AI 요약', icon: Icons.auto_awesome),
          for (final paragraph in data.paragraphs) ...[
            const SizedBox(height: 12),
            Text(paragraph, style: body),
          ],
          for (final (topic, detail) in data.topics) ...[
            const SizedBox(height: 16),
            Text(
              topic,
              style: body.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(detail, style: body.copyWith(fontSize: 15)),
          ],
          const SizedBox(height: 12),
          Text(
            '노랑이가 온라인에 올라온 후기를 모아 정리했어요',
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

/// 학부모 후기 탭의 섹션 제목. 아이콘이 있으면 노란색으로 앞에 붙인다.
class ReviewSectionTitle extends StatelessWidget {
  const ReviewSectionTitle(this.title, {super.key, this.icon});
  final IconData? icon;
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: const Color(0xffffc21a)),
          const SizedBox(width: 6),
        ],
        Text(
          title,
          // 아래 '연관 후기' 제목과 같은 글꼴.
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    ),
  );
}

/// AI 요약 아래에 놓는 '학부모 후기' 제목.
class ParentReviewsTitle extends StatelessWidget {
  const ParentReviewsTitle({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 8),
    child: ReviewSectionTitle('학부모 후기'),
  );
}
