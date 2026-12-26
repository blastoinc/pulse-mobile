import 'package:flutter/material.dart';
import 'labels.dart';
import 'l10n/app_localizations.dart';
import 'l10n/app_localizations_en.dart';
import 'domain.dart';
import 'server.dart';
import 'theme.dart';

class Workspace extends ChangeNotifier {
  final PulseClient? client;
  bool get demo => client == null;
  late PulseCapabilities capabilities;
  late LicenseStatus license;
  List<SetupStep> steps = [];
  Json settings = {};
  List<ResearchRun> runs = [];
  List<Opportunity> items = [];
  List<PlanningWorksheet> sheets = [];
  final _items = <Json>[], _sheets = <Json>[], _runs = <Json>[];
  int _next = 0;
  bool _closed = false;
  Workspace(this.client);
  AppLocalizations _text = AppLocalizationsEn();

  // Rebuild only generated demo copy. Keep edits, tags and worksheet answers.
  void localize(AppLocalizations text) {
    if (!demo || _text.localeName == text.localeName) return;
    _text = text;
    for (final run in _runs) {
      if (run['sample'] == true) {
        run.addAll({
          'industry': text.logistics,
          'persona': text.dispatchers,
          'workflow': text.freight,
        });
      }
      for (final item in _items.where((o) => o['run_id'] == run['id'])) {
        final generated = demoOpportunity(item['pattern'] as int, run, text);
        if (item['edited'] == true) {
          generated.remove('title');
          generated.remove('problem');
          generated.remove('target_customer');
        }
        generated.remove('tags');
        item.addAll(generated);
      }
    }
    for (final item in _items) {
      if (item.containsKey('stress_test')) {
        item['stress_test'] = demoStress(item, text);
      }
    }
    _publish();
  }

  @override
  void dispose() {
    _closed = true;
    client?.close();
    super.dispose();
  }

  void _publish() {
    if (_closed) return;
    if (demo) {
      runs = [
        for (final r in _runs)
          ResearchRun.fromJson({
            ...r,
            'opportunity_count':
                _items.where((o) => o['run_id'] == r['id']).length
          })
      ];
      items = _items.map(Opportunity.fromJson).toList();
      sheets = _sheets.map(PlanningWorksheet.fromJson).toList();
    }
    items.sort((a, b) => b.scores.pulseScore.compareTo(a.scores.pulseScore));
    notifyListeners();
  }

  Future<void> load() async {
    final api = client;
    if (api == null) {
      capabilities = PulseCapabilities.fromJson({
        'api_version': '1',
        'capabilities': {
          'models': ['auto', 'fast', 'reasoning'],
          'prompts': demoPrompts,
          'lenses': demoLenses
        }
      });
      license = LicenseStatus.fromJson({'status': 'trial', 'source': 'demo'});
      steps = const [
        SetupStep('owner', true),
        SetupStep('core', false),
        SetupStep('vibe', false),
        SetupStep('email', false),
        SetupStep('license', true)
      ];
      _generate({
        'sample': true,
        'industry': _text.logistics,
        'persona': _text.dispatchers,
        'workflow': _text.freight,
        'model': 'auto',
        'lenses': demoLenses
      });
      _items.first['stress_test'] = demoStress(_items.first, _text);
      _sheets.add({
        ...demoWorksheet(_items.first, 'sample'),
        'selections': {
          'buyer': ['Team lead']
        }
      });
    } else {
      capabilities = await api.capabilities();
      if (capabilities.models.isEmpty || capabilities.lenses.isEmpty) {
        throw DisplayFormatError(api.messages.noModels);
      }
      await loadSettings();
      await refresh();
    }
    _publish();
  }

  Future<void> loadSettings([Json? changes]) async {
    final api = client!;
    settings = await api.settings(changes);
    final setup = await api.walkthrough();
    license = LicenseStatus.fromJson(object(setup['license']));
    steps = [
      for (final entry in object(setup['checklist']).entries)
        SetupStep(entry.key, entry.value == true)
    ];
    _publish();
  }

  Future<void> refresh() async {
    final api = client;
    if (api != null) {
      final recent = await api.runs();
      final ranked = await api.opportunities();
      final plans = await api.worksheets();
      runs = recent;
      items = ranked;
      sheets = plans;
    }
    _publish();
  }

  void _generate(Json input) {
    final run = {
      ...input,
      'id': 'run${_next++}',
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'source': 'demo'
    };
    final batch = [
      for (final lens in strings(input['lenses']))
        {
          'pattern': demoLenses.indexOf(lens),
          ...demoOpportunity(demoLenses.indexOf(lens), run, _text),
        }
    ];
    _items.insertAll(0, batch);
    _runs.insert(0, run);
  }

  Future<void> research(Json input) async {
    if (demo) {
      _generate(input);
    } else {
      await client!.createRun(input);
    }
    await refresh();
  }

  Json _raw(String id) => _items.firstWhere((o) => o['id'] == id);
  Future<void> stressRun(String id) async {
    if (demo) {
      for (final o in _items.where((o) => o['run_id'] == id)) {
        o['stress_test'] = demoStress(o, _text);
      }
    } else {
      await client!.run(id, stress: true);
    }
    await refresh();
  }

  Future<void> edit(String id, [Json? changes]) async {
    if (demo) {
      final o = _raw(id);
      if (changes == null) {
        o['stress_test'] = demoStress(o, _text);
      } else {
        o.remove('stress_test');
        if (changes.containsKey('title')) o['edited'] = true;
        o.addAll(changes);
      }
    } else {
      final updated = changes == null
          ? await client!.stressTest(id)
          : await client!.updateOpportunity(id, changes);
      items[items.indexWhere((o) => o.id == id)] = updated;
    }
    _publish();
  }

  Future<void> add(Json data) async {
    if (demo) {
      _items.add({
        ...data,
        'id': 'custom${_next++}',
        'mvp_scope': ['Review a sample', 'Record resolution']
      });
    } else {
      await client!.createOpportunity(data);
    }
    await refresh();
  }

  Future<void> remove(String id) async {
    if (demo) {
      _items.removeWhere((o) => o['id'] == id);
      _sheets.removeWhere((w) => w['opportunity_id'] == id);
    } else {
      await client!.deleteOpportunity(id);
    }
    await refresh();
  }

  Future<VibeHandoffResult> handoff(Opportunity o) async {
    if (!demo) return client!.sendToVibe(o.id);
    final plans = sheets
        .where((s) => s.opportunityId == o.id)
        .map((s) => s.markdown(_text, title(s, _text)));
    return VibeHandoffResult.fromJson({
      'sent': false,
      'bundle': {
        'markdown': [
          '# ${o.title}',
          o.summary,
          o.targetCustomer,
          '## ${_text.evidence}',
          ...o.evidence,
          '## ${_text.mvp}',
          ...o.mvpScope.map(_text.option),
          o.architecture,
          ...plans
        ].join('\n\n')
      }
    });
  }

  String title(PlanningWorksheet w, AppLocalizations text) =>
      items.where((o) => o.id == w.opportunityId).firstOrNull?.title ??
      (w.title.isEmpty ? text.worksheet : w.title);
  Future<void> plan(Opportunity o) async {
    if (demo) {
      _sheets.insert(0, demoWorksheet(_raw(o.id), 'plan${_next++}'));
    } else {
      sheets.insert(0, await client!.createWorksheet(o.id));
    }
    _publish();
  }

  Future<void> apply(String id, Json data) async {
    if (demo) {
      _sheets.firstWhere((s) => s['id'] == id).addAll(data);
    } else {
      final saved = await client!.updateWorksheet(id, data);
      sheets[sheets.indexWhere((s) => s.id == id)] = saved;
    }
    _publish();
  }
}

void showFailure(BuildContext context, Object error) {
  final message = switch (error) {
    DisplayFormatError() => error.message,
    DisplayError() => error.message,
    _ => context.l10n.failed,
  };
  notice(context, message);
}

void notice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class ActionButton extends StatefulWidget {
  final String label;
  final Future<void> Function() action;
  const ActionButton(this.label, this.action, {super.key});
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool busy = false, done = false, failed = false;
  Future<void> execute() async {
    setState(() {
      busy = true;
      done = false;
      failed = false;
    });
    try {
      await widget.action();
      if (mounted) setState(() => done = true);
    } catch (e) {
      if (mounted) {
        setState(() => failed = true);
        showFailure(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = PulseTokens.of(context);
    final label = busy ? context.l10n.working : widget.label;
    return Semantics(
        liveRegion: true,
        label: busy
            ? context.l10n.working
            : done
                ? context.l10n.actionDone
                : failed
                    ? context.l10n.actionFailed
                    : widget.label,
        child: DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(pulseRadiusButton),
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: tokens.primaryFill)),
        child: FilledButton(
            onPressed: busy ? null : execute,
            style: FilledButton.styleFrom(
                minimumSize: const Size(pulseTouchTarget, pulseTouchTarget),
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                foregroundColor: tokens.onAccent,
                shadowColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(pulseRadiusButton))),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (busy) ...[
                Icon(Icons.hourglass_top, size: 18, color: tokens.onAccent),
                const SizedBox(width: 8)
              ] else if (done) ...[
                Icon(Icons.check, size: 18, color: tokens.onAccent),
                const SizedBox(width: 8)
              ] else if (failed) ...[
                Icon(Icons.error_outline, size: 18, color: tokens.onAccent),
                const SizedBox(width: 8)
              ],
              Flexible(child: Text(label, textAlign: TextAlign.center))
            ]))));
  }
}

class Panel extends StatelessWidget {
  final List<Widget> children;
  const Panel(this.children, {super.key});
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children)));
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody(this.children, {super.key});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
      child: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children))));
}

class Heading extends StatelessWidget {
  final String text;
  const Heading(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge));
}

Widget input(String label, ValueChanged<String> change,
        {String initial = '',
        bool secret = false,
        int lines = 1,
        Key? key,
        Iterable<String>? autofillHints,
        TextInputType? keyboardType,
        TextInputAction? textInputAction}) =>
    Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: TextFormField(
            key: key,
            initialValue: initial,
            onChanged: change,
            obscureText: secret,
            maxLines: lines,
            autofillHints: autofillHints,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            decoration: InputDecoration(labelText: label)));
