import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/community/parenting_debate.dart';

void main() {
  test("지난 토론 댓글 수와 마지막 활동", () {
    final now = DateTime.utc(2027, 1, 2);
    expect(debateActivity(0, null, now), "댓글 0개");
    expect(
      debateActivity(3, now.subtract(const Duration(minutes: 10)), now),
      "댓글 3개 · 최근 댓글 10분 전",
    );
  });
  test('한국 시간 오전 9시 경계와 월 변경', () {
    expect(
      untilNextDebate(DateTime.parse('2027-01-01T08:59:59+09:00')),
      const Duration(seconds: 1),
    );
    expect(
      untilNextDebate(DateTime.parse('2027-01-01T09:00:00+09:00')),
      const Duration(days: 1),
    );
    expect(
      untilNextDebate(DateTime.parse('2026-12-31T23:59:00Z')),
      const Duration(minutes: 1),
    );
  });
}
