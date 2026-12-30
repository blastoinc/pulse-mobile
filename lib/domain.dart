import 'l10n/app_localizations.dart';
import 'l10n/app_localizations_en.dart';
import 'labels.dart';

class DisplayError implements Exception {
  final String message;
  const DisplayError(this.message);
  @override
  String toString() => message;
}

class DisplayFormatError extends FormatException {
  const DisplayFormatError(super.message);
}

typedef Json = Map<String, Object?>;

Json object(Object? v) => v is Json ? v : const {};
List<Json> rows(Object? v) => v is List ? v.whereType<Json>().toList() : [];
List<String> strings(Object? v) =>
    v is List ? v.whereType<String>().toList() : [];
String str(Object? v, [String fallback = '']) => v is String ? v : fallback;
DateTime? date(Object? v) => v is int
    ? DateTime.fromMillisecondsSinceEpoch(v)
    : DateTime.tryParse(str(v));

class ScoreBreakdown {
  final double painSeverity,
      frequency,
      willingnessToPay,
      marketGap,
      buildFeasibility;
  final int? _reported;
  const ScoreBreakdown(this.painSeverity, this.frequency, this.willingnessToPay,
      this.marketGap, this.buildFeasibility,
      [this._reported]);
  factory ScoreBreakdown.fromJson(Json j) {
    double signal(String k) => ((j[k] as num?) ?? 50).clamp(0, 100).toDouble();
    return ScoreBreakdown(
        signal('pain_severity'),
        signal('frequency'),
        signal('willingness_to_pay'),
        signal('market_gap'),
        signal('build_feasibility'),
        (j['pulse_score'] as num?)?.round());
  }
  int get pulseScore =>
      _reported ??
      ((30 * painSeverity +
                  20 * frequency +
                  20 * willingnessToPay +
                  15 * marketGap +
                  15 * buildFeasibility) /
              100)
          .round();
  String get formatted => '$pulseScore/100';
  Map<String, double> get signals => {
        'Pain severity': painSeverity,
        'Frequency': frequency,
        'Willingness to pay': willingnessToPay,
        'Market gap': marketGap,
        'Build feasibility': buildFeasibility
      };
}

class StressTest {
  final List<String> failureModes, distributionHurdles, validationExperiments;
  final String whyUnsolved, verdict;
  StressTest.fromJson(Json j)
      : failureModes = strings(j['failure_modes']),
        distributionHurdles = strings(j['distribution_hurdles']),
        validationExperiments = strings(j['validation_experiments']),
        whyUnsolved = str(j['why_unsolved']),
        verdict = str(j['verdict']);
}

class Opportunity {
  final String id,
      runId,
      title,
      summary,
      targetCustomer,
      industry,
      status,
      architecture;
  final List<String> tags, evidence, mvpScope;
  final ScoreBreakdown scores;
  final StressTest? stressTest;
  final bool sentToVibe;
  final String? vibeProjectUrl;
  final DateTime? createdAt;
  Opportunity.fromJson(Json j)
      : id = str(j['id']),
        runId = str(j['run_id']),
        title = str(j['title']),
        summary = str(j['problem'] ?? j['summary']),
        targetCustomer = str(j['target_customer']),
        industry = str(j['industry']),
        architecture = str(j['architecture']),
        evidence = strings(j['evidence']),
        mvpScope = strings(j['mvp_scope']),
        tags = strings(j['tags']),
        status = str(
            j['status'],
            strings(j['tags'])
                    .where((t) => t.startsWith('status:'))
                    .firstOrNull
                    ?.substring(7) ??
                'New'),
        scores = ScoreBreakdown.fromJson(object(j['score'] ?? j['scores'])),
        stressTest = j['stress_test'] == null
            ? null
            : StressTest.fromJson(object(j['stress_test'])),
        sentToVibe = j['sent_to_vibe'] == true,
        vibeProjectUrl = j['vibe_project_url'] as String?,
        createdAt = date(j['created_at']);
}

class ResearchRun {
  final String id, query, industry, persona, model, status;
  final List<String> lenses;
  final int opportunityCount;
  final DateTime? createdAt;
  ResearchRun.fromJson(Json j)
      : id = str(j['id']),
        query = str(j['workflow'] ?? j['query']),
        industry = str(j['industry']),
        persona = str(j['persona']),
        model = str(j['model']),
        status = str(j['status'] ?? j['source'], 'complete'),
        lenses = strings(j['lenses']),
        opportunityCount = (j['opportunity_count'] as int?) ??
            strings(j['opportunity_ids']).length,
        createdAt = date(j['created_at']);
}

class WorksheetField {
  final String id, label;
  final bool multiple;
  final List<String> options, defaults;
  WorksheetField.fromJson(Json j)
      : id = str(j['id']),
        label = str(j['label']),
        multiple = j['type'] == 'checkboxes',
        options = strings(j['options']),
        defaults = strings(j['defaults']);
}

class WorksheetSection extends WorksheetField {
  final List<String> selected;
  final String notes;
  WorksheetSection.fromJson(super.j,
      [Json selections = const {}, Json comments = const {}])
      : selected = strings(selections[j['id']]),
        notes = str(comments[j['id']] ?? j['custom_notes']),
        super.fromJson();
  bool get complete => selected.isNotEmpty || notes.trim().isNotEmpty;
}

class PlanningWorksheet {
  final String id, opportunityId, title;
  final List<WorksheetSection> sections;
  late final int completionPct;
  PlanningWorksheet.fromJson(Json j)
      : id = str(j['id']),
        opportunityId = str(j['opportunity_id']),
        title = str(j['title']),
        sections = [
          for (final s in rows(j['sections']))
            WorksheetSection.fromJson(
                s, object(j['selections']), object(j['notes']))
        ] {
    completionPct = (j['completion_pct'] as int?) ?? completion(sections);
  }
  static int completion(List<WorksheetSection> sections) => sections.isEmpty
      ? 0
      : (100 * sections.where((s) => s.complete).length / sections.length)
          .round();
  String get markdownExport {
    final text = AppLocalizationsEn();
    return markdown(text, title.isEmpty ? text.worksheet : title);
  }

  String markdown(AppLocalizations text, String heading) {
    final content = sections.map((section) {
      final suggested = section.selected.isEmpty;
      final values = suggested ? section.defaults : section.selected;
      final choices = values.map(text.option).join(', ');
      return '### ${text.option(section.label)}\n'
          '${suggested ? text.suggested(choices) : choices}\n${section.notes}';
    }).join('\n\n');
    return '# $heading\n\n## ${text.planHeader} ($completionPct%)\n\n$content';
  }
}

class SetupStep {
  final String name;
  final bool done;
  const SetupStep(this.name, this.done);
}

class PulseCapabilities {
  final String apiVersion;
  final List<String> lenses, models;
  final List<WorksheetField> prompts;

  /// Whether the first owner needs a setup code. Older servers report
  /// invite_only_signup and take the same code.
  final bool setupCode;

  /// Whether the server says that nobody can register.
  final bool registrationClosed;
  PulseCapabilities.fromJson(Json j)
      : apiVersion = j['api_version'].toString(),
        setupCode = object(j['capabilities'])['setup_code_required'] == true ||
            object(j['capabilities'])['invite_only_signup'] == true,
        registrationClosed =
            object(j['capabilities'])['invite_codes'] == false &&
                object(j['capabilities'])['invite_only_signup'] != true,
        lenses = strings(object(j['capabilities'])['lenses']),
        models = strings(object(j['capabilities'])['models']),
        prompts = rows(object(j['capabilities'])['prompts'])
            .map(WorksheetField.fromJson)
            .toList();
}

class VibeHandoffResult {
  final bool sent;
  final String brief, projectUrl;
  final Json bundle;
  VibeHandoffResult.fromJson(Json j)
      : sent = j['sent'] == true,
        bundle = object(j['bundle']),
        brief = str(object(j['bundle'])['markdown'] ?? j['brief']),
        projectUrl = str(object(j['result'])['url'] ??
            object(j['result'])['project_url'] ??
            j['vibe_project_url']);
}

Json prompt(String id, String label, List<String> options,
        [bool multiple = false]) =>
    {
      'id': id,
      'label': label,
      'options': options,
      'defaults': [options.first],
      'type': multiple ? 'checkboxes' : 'dropdown'
    };
final demoPrompts = [
  prompt('buyer', 'Who approves a purchase?',
      ['Team lead', 'Founder', 'Procurement']),
  prompt('signals', 'What evidence can you collect?',
      ['Interviews', 'Support tickets', 'Time logs', 'Paid pilots'], true)
];
const demoLenses = [
  'pain_mining',
  'willingness_to_pay',
  'incumbent_weakness',
  'workflow_bottlenecks',
  'regulatory_shifts'
];
const demoPatterns = [
  (
    'Recovery queue',
    'Missing documents trigger repeat calls',
    'Check required fields',
    95,
    92,
    88,
    76,
    90
  ),
  (
    'Cost tracker',
    'Correction costs disappear into overtime',
    'Estimate cost per delay',
    78,
    76,
    94,
    62,
    88
  ),
  (
    'Exception inbox',
    'Teams track exceptions in private spreadsheets',
    'Import exceptions',
    81,
    74,
    82,
    90,
    71
  ),
  (
    'Handoff monitor',
    'Approvals stall between shifts',
    'Assign a reviewer',
    84,
    92,
    75,
    72,
    82
  ),
  (
    'Policy change log',
    'Old checklists miss new requirements',
    'Version the checklist',
    92,
    52,
    86,
    84,
    61
  ),
];
Json demoOpportunity(int index, Json run, AppLocalizations text) {
  final workflow = str(run['workflow']);
  final persona = str(run['persona']);
  final p = demoPatterns[index];
  final answers = object(run['selections']);
  final buyer = strings(answers['buyer']).firstOrNull ?? 'Team lead';
  final signals = strings(answers['signals']);
  return {
    'id': '${run["id"]}-$index',
    'run_id': run['id'],
    'title': run['selections'] == null
        ? text.option(p.$1)
        : text.forWorkflow(text.option(p.$1), workflow),
    'problem': text.during(text.option(p.$2), workflow),
    'target_customer': run['persona'],
    'industry': run['industry'],
    'tags': [demoLenses[index]],
    'evidence': [
      text.interview(persona),
      if (signals.isNotEmpty)
        text.ask(text.option(buyer), signals.map(text.option).join(', ')),
      ...object(run['notes'])
          .values
          .whereType<String>()
          .where((v) => v.trim().isNotEmpty),
    ],
    'mvp_scope': [p.$3, 'Assign an owner', 'Track time saved'],
    'architecture': text.architecture,
    'score': {
      'pain_severity': p.$4,
      'frequency': p.$5,
      'willingness_to_pay': p.$6,
      'market_gap': p.$7,
      'build_feasibility': p.$8
    }
  };
}

Json demoStress(Json o, AppLocalizations text) => {
      'failure_modes': [text.workaround(str(o['title'])), text.alerts],
      'distribution_hurdles': [text.permission],
      'why_unsolved': text.rules,
      'validation_experiments': [
        text.shadow(str(o['target_customer'])),
        text.manual
      ],
      'verdict': text.verdict
    };
Json demoWorksheet(Json o, String id) => {
      'id': id,
      'title': o['title'],
      'opportunity_id': o['id'],
      'sections': [
        ...demoPrompts,
        prompt('scope', 'First release', strings(o['mvp_scope']), true),
        prompt('decision', 'Success threshold',
            ['Two paid pilots', '25% time saved', 'Three weekly incidents'])
      ]
    };
