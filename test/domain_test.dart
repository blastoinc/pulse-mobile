import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_mobile/domain.dart';
import 'package:pulse_mobile/workspace.dart';

void main() {
  test('Weighted score rounds once and respects the reported score', () {
    const score = ScoreBreakdown(90, 85, 68, 64, 89);
    expect(score.pulseScore, 81);
    expect(score.formatted, '81/100');
    expect(ScoreBreakdown.fromJson({'pulse_score': 73}).pulseScore, 73);
    expect(const ScoreBreakdown(100, 0, 0, 0, 0).pulseScore, 30);
  });
  test('Parses v1 problem, signals, stress test and run metadata', () {
    final o = Opportunity.fromJson({
      'id': 'x',
      'problem': 'Stalled reviews',
      'score': {'market_gap': 67.5},
      'stress_test': {
        'failure_modes': ['No demand']
      },
      'tags': ['status:Validating']
    });
    expect(o.summary, 'Stalled reviews');
    expect(o.scores.marketGap, 67.5);
    expect(o.stressTest!.failureModes, ['No demand']);
    expect(o.status, 'Validating');
    final run = ResearchRun.fromJson({
      'workflow': 'Intake',
      'created_at': 1700000000000,
      'opportunity_ids': ['x', 'y']
    });
    expect(run.query, 'Intake');
    expect(run.opportunityCount, 2);
    expect(run.createdAt!.millisecondsSinceEpoch, 1700000000000);
  });
  test('Completion counts notes or selections but ignores suggestions', () {
    final sheet = PlanningWorksheet.fromJson({
      'sections': [
        ...demoPrompts,
        prompt('third', 'Goal', ['A'])
      ],
      'notes': {'buyer': 'Ask the lead'},
      'selections': {
        'signals': ['Time logs']
      }
    });
    expect(sheet.completionPct, 67);
    expect(sheet.markdownExport, contains('Suggested: A'));
    expect(sheet.markdownExport, contains('Ask the lead'));
    expect(PlanningWorksheet.completion([]), 0);
  });
  test('Demo has linked, ranked opportunities with isolated state', () async {
    final demo = Workspace(null);
    addTearDown(demo.dispose);
    await demo.load();
    expect(demo.runs.single.opportunityCount, demoLenses.length);
    expect(demo.items.map((o) => o.id).toSet(), hasLength(demoLenses.length));
    expect(demo.items.every((o) => o.runId == demo.runs.single.id), isTrue);
    expect(demo.items.first.title, 'Recovery queue');
    expect(demo.items.first.stressTest!.verdict, isNotEmpty);
    expect(demo.sheets.single.opportunityId, demo.items.first.id);
    expect(demo.sheets.single.completionPct, 25);
    expect((await demo.handoff(demo.items.first)).sent, isFalse);
  });
}
