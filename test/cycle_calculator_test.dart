import 'package:flutter_test/flutter_test.dart';
import 'package:yoursavings/features/period/cycle_calculator.dart';

void main() {
  test('does not assume a standard cycle with too little history', () {
    final estimate = estimateCycle([
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 29),
    ], today: DateTime(2026, 2, 10));

    expect(estimate.historyCount, 2);
    expect(estimate.medianCycleDays, isNull);
    expect(estimate.nextPeriodStart, isNull);
    expect(estimate.ovulationDate, isNull);
  });

  test('estimates a next date but withholds ovulation with two intervals', () {
    final estimate = estimateCycle([
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 29),
      DateTime(2026, 2, 26),
    ], today: DateTime(2026, 3, 1));

    expect(estimate.medianCycleDays, 28);
    expect(estimate.nextPeriodStart, DateTime(2026, 3, 26));
    expect(estimate.ovulationDate, isNull);
  });

  test('reports a broad date range for irregular cycles', () {
    final estimate = estimateCycle([
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 26),
      DateTime(2026, 2, 26),
      DateTime(2026, 4, 2),
    ], today: DateTime(2026, 4, 5));

    expect(estimate.isIrregular, isTrue);
    expect(estimate.earliestPeriodStart, DateTime(2026, 4, 27));
    expect(estimate.latestPeriodStart, DateTime(2026, 5, 7));
    expect(estimate.ovulationDate, isNull);
    expect(estimate.fertileStart, isNull);
  });

  test('requires three regular intervals for ovulation estimates', () {
    final estimate = estimateCycle([
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 29),
      DateTime(2026, 2, 26),
      DateTime(2026, 3, 26),
    ], today: DateTime(2026, 3, 30));

    expect(estimate.hasOvulationEstimate, isTrue);
    expect(estimate.ovulationDate, DateTime(2026, 4, 9));
    expect(estimate.fertileStart, DateTime(2026, 4, 4));
    expect(estimate.fertileEnd, DateTime(2026, 4, 10));
  });
}
