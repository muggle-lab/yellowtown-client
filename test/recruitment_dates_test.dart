import 'package:flutter_test/flutter_test.dart';
import 'package:yellow_town/recruitment_dates.dart';

void main() {
  test('each recruitment period includes its entire final Korean date', () {
    final periods = [
      {'starts_on': '2026-12-01', 'ends_on': '2026-12-15'},
      {'starts_on': '2027-02-14', 'ends_on': '2027-02-14'},
    ];
    bool visible(String instant) =>
        activeRecruitment(periods, DateTime.parse(instant)) != null;
    expect(visible('2026-11-30T14:59:59Z'), isFalse);
    expect(visible('2026-11-30T15:00:00Z'), isTrue);
    expect(visible('2026-12-15T14:59:59.999Z'), isTrue);
    expect(visible('2026-12-15T15:00:00Z'), isFalse);
    expect(visible('2027-02-13T15:00:00Z'), isTrue);
    expect(visible('2027-02-14T15:00:00Z'), isFalse);
  });
}
