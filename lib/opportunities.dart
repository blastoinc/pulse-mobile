import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'domain.dart';
import 'workspace.dart';

class Opportunities extends StatefulWidget {
  final Workspace w;
  const Opportunities(this.w, {super.key});
  @override
  State<Opportunities> createState() => _OpportunitiesState();
}

class _OpportunitiesState extends State<Opportunities> {
  String filter = 'All', query = '';
  bool matches(Opportunity o) {
    if (![o.title, o.summary, o.targetCustomer, ...o.tags]
        .join(' ')
        .toLowerCase()
        .contains(query)) {
      return false;
    }
    return switch (filter) {
      'Saved' => o.tags.contains('saved'),
      '80+' => o.scores.pulseScore >= 80,
      'Tested' => o.stressTest != null,
      _ => true
    };
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.w.items.where(matches);
    return PageBody([
      Row(children: [
        const Expanded(child: Heading('Ranked opportunities')),
        IconButton(
            tooltip: 'Add opportunity',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => editProblem(context, widget.w))
      ]),
      input('Search problems or tags',
          (v) => setState(() => query = v.trim().toLowerCase())),
      Wrap(spacing: 6, children: [
        for (final f in ['All', 'Saved', '80+', 'Tested'])
          ChoiceChip(
              label: Text(f),
              selected: f == filter,
              onSelected: (_) => setState(() => filter = f))
      ]),
      if (results.isEmpty) const Text('No matching opportunities.'),
      for (final o in results)
        Card(
            child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => _Detail(widget.w, o.id))),
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            CircleAvatar(child: Text('${o.scores.pulseScore}')),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('Pulse Score · ${o.status}'),
                                  Text(o.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium)
                                ])),
                            Icon(o.tags.contains('saved')
                                ? Icons.bookmark
                                : Icons.chevron_right)
                          ]),
                          const SizedBox(height: 10),
                          Text(o.summary),
                          const SizedBox(height: 8),
                          Text(o.targetCustomer,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary))
                        ]))))
    ]);
  }
}

Future<void> editProblem(BuildContext context, Workspace w, [Opportunity? o]) {
  String title = o?.title ?? '',
      problem = o?.summary ?? '',
      customer = o?.targetCustomer ?? '';
  return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
              scrollable: true,
              title: Text(o == null ? 'Add opportunity' : 'Edit opportunity'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                input('Title', (v) => title = v, initial: title),
                input('Problem', (v) => problem = v,
                    initial: problem, lines: 3),
                input('Target customer', (v) => customer = v, initial: customer)
              ]),
              actions: [
                ActionButton('Save opportunity', () async {
                  if ([title, problem, customer].any((s) => s.trim().isEmpty)) {
                    throw const FormatException('Complete all fields');
                  }
                  final data = {
                    'title': title,
                    'problem': problem,
                    'target_customer': customer
                  };
                  if (o == null) {
                    await w.add(data);
                  } else {
                    await w.edit(o.id, data);
                  }
                  if (context.mounted) {
                    Navigator.pop(context);
                  }
                })
              ]));
}

class _Detail extends StatelessWidget {
  final Workspace w;
  final String id;
  const _Detail(this.w, this.id);
  Future<void> send(BuildContext context, Opportunity o) async {
    final result = await w.handoff(o);
    if (!context.mounted) return;
    final url = Uri.tryParse(result.projectUrl);
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                scrollable: true,
                title: Text(result.sent
                    ? 'Sent to Blasto Vibe'
                    : w.demo
                        ? 'Demo brief · nothing sent'
                        : 'Blasto Vibe offline · export brief'),
                content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(result.brief),
                      if (!result.sent && !w.demo)
                        ExpansionTile(
                            title: const Text('JSON bundle'),
                            children: [
                              SelectableText(jsonEncode(result.bundle))
                            ])
                    ]),
                actions: [
                  if (url != null && url.scheme == 'https')
                    ActionButton('Open project', () async {
                      if (!await launchUrl(url)) {
                        throw Exception('Cannot open project');
                      }
                    }),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'))
                ]));
  }

  Future<void> remove(BuildContext context) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Delete opportunity and its worksheets?'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Delete'))
                ]));
    if (ok != true) return;
    await w.remove(id);
    if (context.mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Opportunity')),
      body: SafeArea(
          child: ListenableBuilder(
              listenable: w,
              builder: (context, child) {
                final o = w.items.where((o) => o.id == id).firstOrNull;
                if (o == null) return const SizedBox.shrink();
                final stress = o.stressTest;
                final saved = o.tags.contains('saved');
                return PageBody([
                  Heading(o.title),
                  Text(o.summary),
                  Text(o.targetCustomer),
                  Panel([
                    Heading('Pulse Score · ${o.scores.formatted}'),
                    for (final s in o.scores.signals.entries) ...[
                      Text('${s.key}  ${s.value.round()}'),
                      LinearProgressIndicator(value: s.value / 100),
                      const SizedBox(height: 10)
                    ]
                  ]),
                  Panel([
                    const Heading("Devil's Advocate"),
                    if (stress != null) ...[
                      Text(stress.verdict,
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final entry in {
                        'Failure modes': stress.failureModes,
                        'Distribution hurdles': stress.distributionHurdles,
                        'Why unsolved': [stress.whyUnsolved],
                        'Validation experiments': stress.validationExperiments
                      }.entries) ...[
                        const SizedBox(height: 12),
                        Text(entry.key,
                            style: Theme.of(context).textTheme.titleSmall),
                        for (final line in entry.value) Text('• $line')
                      ]
                    ] else
                      const Text(
                          'Challenge demand and distribution assumptions.'),
                    ActionButton('Run stress test', () => w.edit(id))
                  ]),
                  ActionButton('Send to Blasto Vibe', () => send(context, o)),
                  ActionButton('Create worksheet', () async {
                    await w.plan(o);
                    if (context.mounted) {
                      notice(context, 'Plan added to Worksheets');
                    }
                  }),
                  Panel([
                    const Heading('Evidence and MVP'),
                    for (final line in [
                      ...o.evidence,
                      ...o.mvpScope,
                      o.architecture
                    ])
                      Text(line),
                    ActionButton(
                        saved ? 'Unsave' : 'Save',
                        () => w.edit(id, {
                              'tags': saved
                                  ? (o.tags.toList()..remove('saved'))
                                  : [...o.tags, 'saved']
                            })),
                    _Tags(w, o, key: ValueKey(o.tags.join(','))),
                    TextButton(
                        onPressed: () => editProblem(context, w, o),
                        child: const Text('Edit opportunity')),
                    if (!w.demo) _Sharing(w, id),
                    ActionButton('Delete opportunity', () => remove(context))
                  ])
                ]);
              })));
}

class _Tags extends StatefulWidget {
  final Workspace w;
  final Opportunity o;
  const _Tags(this.w, this.o, {super.key});
  @override
  State<_Tags> createState() => _TagsState();
}

class _TagsState extends State<_Tags> {
  late String tags = widget.o.tags
          .where((s) => !s.startsWith('status:') && s != 'saved')
          .join(', '),
      status = widget.o.status;
  @override
  Widget build(BuildContext context) => Column(children: [
        input('Tags separated by commas', (v) => tags = v, initial: tags),
        Wrap(spacing: 6, children: [
          for (final s in ['New', 'Validating', 'Archived'])
            ChoiceChip(
                label: Text(s),
                selected: status == s,
                onSelected: (_) => setState(() => status = s))
        ]),
        ActionButton(
            'Update tags and status',
            () => widget.w.edit(widget.o.id, {
                  'tags': {
                    ...tags
                        .split(',')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty && !s.startsWith('status:')),
                    if (widget.o.tags.contains('saved')) 'saved',
                    'status:$status'
                  }.toList()
                }))
      ]);
}

class _Sharing extends StatefulWidget {
  final Workspace w;
  final String id;
  const _Sharing(this.w, this.id);
  @override
  State<_Sharing> createState() => _SharingState();
}

class _SharingState extends State<_Sharing> {
  String email = '', role = 'viewer';
  List<Json> shares = [];
  Future<void> load([Json? data]) async {
    final result = await widget.w.client!.shares(widget.id, data);
    if (mounted) {
      setState(() => shares = result);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ExpansionTile(title: const Text('Project sharing'), children: [
        ActionButton('List teammates', () => load()),
        for (final s in shares) Text('${s["email"]} · ${s["role"]}'),
        input('Teammate email', (v) => email = v),
        Wrap(children: [
          for (final r in ['viewer', 'editor'])
            ChoiceChip(
                label: Text(r),
                selected: role == r,
                onSelected: (_) => setState(() => role = r))
        ]),
        ActionButton(
            'Share project', () => load({'email': email.trim(), 'role': role}))
      ]);
}
