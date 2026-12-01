class CycleEstimate {
  const CycleEstimate({
    required this.historyCount,
    required this.medianCycleDays,
    required this.nextPeriodStart,
    required this.earliestPeriodStart,
    required this.latestPeriodStart,
    required this.ovulationDate,
    required this.fertileStart,
    required this.fertileEnd,
    required this.isIrregular,
    required this.phaseLabel,
  });

  final int historyCount;
  final int? medianCycleDays;
  final DateTime? nextPeriodStart;
  final DateTime? earliestPeriodStart;
  final DateTime? latestPeriodStart;
  final DateTime? ovulationDate;
  final DateTime? fertileStart;
  final DateTime? fertileEnd;
  final bool isIrregular;
  final String? phaseLabel;

  bool get hasPrediction => nextPeriodStart != null;
  bool get hasOvulationEstimate => ovulationDate != null;
}

CycleEstimate estimateCycle(
  List<DateTime> periodStarts, {
  DateTime? today,
  DateTime? latestPeriodEnd,
}) {
  final sorted = periodStarts.map(_dateOnly).toSet().toList()..sort();
  if (sorted.length < 3) {
    return CycleEstimate(
      historyCount: sorted.length,
      medianCycleDays: null,
      nextPeriodStart: null,
      earliestPeriodStart: null,
      latestPeriodStart: null,
      ovulationDate: null,
      fertileStart: null,
      fertileEnd: null,
      isIrregular: false,
      phaseLabel: null,
    );
  }

  final lengths = <int>[];
  for (var i = 1; i < sorted.length; i++) {
    final days = sorted[i].difference(sorted[i - 1]).inDays;
    if (days >= 15 && days <= 60) lengths.add(days);
  }
  if (lengths.length < 2) {
    return CycleEstimate(
      historyCount: sorted.length,
      medianCycleDays: null,
      nextPeriodStart: null,
      earliestPeriodStart: null,
      latestPeriodStart: null,
      ovulationDate: null,
      fertileStart: null,
      fertileEnd: null,
      isIrregular: true,
      phaseLabel: null,
    );
  }

  final ordered = [...lengths]..sort();
  final median = ordered[ordered.length ~/ 2];
  final irregular = ordered.last - ordered.first > 7;
  final lastStart = sorted.last;
  final nextDate = lastStart.add(Duration(days: median));
  final earliest = irregular
      ? lastStart.add(Duration(days: ordered.first))
      : nextDate;
  final latest = irregular
      ? lastStart.add(Duration(days: ordered.last))
      : nextDate;
  final regularAndAdequate = !irregular && lengths.length >= 3;
  final ovulation = regularAndAdequate
      ? nextDate.subtract(const Duration(days: 14))
      : null;
  final current = _dateOnly(today ?? DateTime.now());
  final daysSinceStart = current.difference(lastStart).inDays;
  final phase = switch (daysSinceStart) {
    < 0 => null,
    _
        when latestPeriodEnd != null &&
            current.isBefore(
              _dateOnly(latestPeriodEnd).add(const Duration(days: 1)),
            ) =>
      'Menstrual phase (recorded)',
    _ when current.isAfter(nextDate) => 'Period may be late; cycle varies',
    _
        when ovulation != null &&
            daysSinceStart == ovulation.difference(lastStart).inDays =>
      'Ovulation phase (estimate)',
    _
        when ovulation != null &&
            daysSinceStart < ovulation.difference(lastStart).inDays =>
      'Follicular phase (estimate)',
    _ => 'Luteal phase (estimate)',
  };
  return CycleEstimate(
    historyCount: sorted.length,
    medianCycleDays: median,
    nextPeriodStart: nextDate,
    earliestPeriodStart: earliest,
    latestPeriodStart: latest,
    ovulationDate: ovulation,
    fertileStart: ovulation?.subtract(const Duration(days: 5)),
    fertileEnd: ovulation?.add(const Duration(days: 1)),
    isIrregular: irregular,
    phaseLabel: phase,
  );
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);
