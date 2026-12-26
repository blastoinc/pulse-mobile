import 'dart:convert';
import 'package:flutter/material.dart';
import 'labels.dart';
import 'package:url_launcher/url_launcher.dart';
import 'domain.dart';
import 'markdown_view.dart';
import 'theme.dart';
import 'worksheets.dart';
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
        Expanded(child: Heading(context.l10n.ranked)),
        IconButton(
            tooltip: context.l10n.addOpportunity,
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => editProblem(context, widget.w))
      ]),
      input(context.l10n.search,
          (v) => setState(() => query = v.trim().toLowerCase())),
      Wrap(spacing: 6, children: [
        for (final f in ['All', 'Saved', '80+', 'Tested'])
          ChoiceChip(
              label: Text(context.l10n.option(f)),
              selected: f == filter,
              onSelected: (_) => setState(() => filter = f))
      ]),
      if (results.isEmpty) Text(context.l10n.noMatches),
      for (final o in results)
        Card(
            child: InkWell(
                borderRadius: BorderRadius.circular(pulseRadiusCard),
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
                                  Text(context.l10n
                                      .score(context.l10n.option(o.status))),
                                  const SizedBox(height: 6),
                                  StatusPill(context.l10n.option(o.status),
                                      kind: statusKind(o.status)),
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
                                  color: PulseTokens.of(context).muted))
                        ])))),
      Worksheets(widget.w)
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
              title: Text(o == null
                  ? context.l10n.addOpportunity
                  : context.l10n.editOpportunity),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                input(context.l10n.titleLabel, (v) => title = v,
                    initial: title),
                input(context.l10n.problem, (v) => problem = v,
                    initial: problem, lines: 3),
                input(context.l10n.customer, (v) => customer = v,
                    initial: customer)
              ]),
              actions: [
                ActionButton(context.l10n.saveOpportunity, () async {
                  if ([title, problem, customer].any((s) => s.trim().isEmpty)) {
                    throw DisplayFormatError(context.l10n.completeFields);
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
                    ? context.l10n.sent
                    : w.demo
                        ? context.l10n.demoBrief
                        : context.l10n.offlineBrief),
                content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PulseMarkdown(result.brief),
                      if (!result.sent && !w.demo)
                        ExpansionTile(
                            title: Text(context.l10n.bundle),
                            children: [
                              SelectableText(jsonEncode(result.bundle))
                            ])
                    ]),
                actions: [
                  if (url != null && url.scheme == 'https')
                    ActionButton(context.l10n.openProject, () async {
                      final error = context.l10n.cannotOpen;
                      if (!await launchUrl(url)) {
                        throw DisplayError(error);
                      }
                    }),
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.l10n.close))
                ]));
  }

  Future<void> remove(BuildContext context) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) =>
            AlertDialog(title: Text(context.l10n.confirmDelete), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(context.l10n.cancel)),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(context.l10n.delete))
            ]));
    if (ok != true) return;
    await w.remove(id);
    if (context.mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(context.l10n.opportunity)),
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
                    Heading(context.l10n.score(o.scores.formatted)),
                    for (final s in o.scores.signals.entries) ...[
                      Text('${context.l10n.option(s.key)}  ${s.value.round()}'),
                      LinearProgressIndicator(value: s.value / 100),
                      const SizedBox(height: 10)
                    ]
                  ]),
                  Panel([
                    Heading(context.l10n.advocate),
                    if (stress != null) ...[
                      Text(stress.verdict,
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final entry in {
                        context.l10n.failureModes: stress.failureModes,
                        context.l10n.hurdles: stress.distributionHurdles,
                        context.l10n.unsolved: [stress.whyUnsolved],
                        context.l10n.experiments: stress.validationExperiments
                      }.entries) ...[
                        const SizedBox(height: 12),
                        Text(entry.key,
                            style: Theme.of(context).textTheme.titleSmall),
                        for (final line in entry.value) Text('• $line')
                      ]
                    ] else
                      Text(context.l10n.challenge),
                    ActionButton(context.l10n.stress, () => w.edit(id))
                  ]),
                  ActionButton(context.l10n.send, () => send(context, o)),
                  ActionButton(context.l10n.createWorksheet, () async {
                    await w.plan(o);
                    if (context.mounted) {
                      notice(context, context.l10n.planAdded);
                    }
                  }),
                  Panel([
                    Heading(context.l10n.evidenceMvp),
                    for (final line in [
                      ...o.evidence,
                      ...o.mvpScope.map(context.l10n.option),
                      o.architecture
                    ])
                      Text(line),
                    ActionButton(
                        saved ? context.l10n.unsave : context.l10n.save,
                        () => w.edit(id, {
                              'tags': saved
                                  ? (o.tags.toList()..remove('saved'))
                                  : [...o.tags, 'saved']
                            })),
                    _Tags(w, o, key: ValueKey(o.tags.join(','))),
                    TextButton(
                        onPressed: () => editProblem(context, w, o),
                        child: Text(context.l10n.editOpportunity)),
                    if (!w.demo) _Sharing(w, id),
                    ActionButton(
                        context.l10n.deleteOpportunity, () => remove(context))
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
        input(context.l10n.tags, (v) => tags = v, initial: tags),
        Wrap(spacing: 6, children: [
          for (final s in ['New', 'Validating', 'Archived'])
            ChoiceChip(
                label: Text(context.l10n.option(s)),
                selected: status == s,
                onSelected: (_) => setState(() => status = s))
        ]),
        ActionButton(
            context.l10n.updateTags,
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
      ExpansionTile(title: Text(context.l10n.sharing), children: [
        ActionButton(context.l10n.teammates, () => load()),
        for (final s in shares)
          Text('${s["email"]} · ${context.l10n.option(str(s['role']))}'),
        input(context.l10n.teammateEmail, (v) => email = v),
        Wrap(children: [
          for (final r in ['viewer', 'editor'])
            ChoiceChip(
                label: Text(context.l10n.option(r)),
                selected: role == r,
                onSelected: (_) => setState(() => role = r))
        ]),
        ActionButton(context.l10n.share,
            () => load({'email': email.trim(), 'role': role}))
      ]);
}
