import 'package:flutter/material.dart';
import 'labels.dart';
import 'date_format.dart';
import 'theme.dart';
import 'workspace.dart';
import 'worksheets.dart';

class Discover extends StatefulWidget {
  final Workspace w;
  const Discover(this.w, {super.key});
  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  late final caps = widget.w.capabilities;
  late final lenses = caps.lenses.toSet();
  late final draft = Decisions(caps.prompts);
  String? _industry, _persona, _workflow;
  String get industry =>
      _industry ?? (widget.w.demo ? context.l10n.healthcare : '');
  String get persona =>
      _persona ?? (widget.w.demo ? context.l10n.managers : '');
  String get workflow =>
      _workflow ?? (widget.w.demo ? context.l10n.intake : '');
  late String model = caps.models.first;
  Future<void> launch() async {
    if ([industry, persona, workflow].any((v) => v.trim().isEmpty) ||
        lenses.isEmpty) {
      notice(context, context.l10n.requiredResearch);
      return;
    }
    await widget.w.research({
      'industry': industry.trim(),
      'persona': persona.trim(),
      'workflow': workflow.trim(),
      'lenses': lenses.toList(),
      'model': model,
      ...draft.data
    });
    if (!mounted) return;
    notice(context, context.l10n.researchComplete);
  }

  @override
  Widget build(BuildContext context) => PageBody([
        Heading(context.l10n.newRun),
        Panel([
          input(context.l10n.industry, (v) => _industry = v,
              initial: industry,
              key: ValueKey('industry-${context.l10n.localeName}')),
          input(context.l10n.persona, (v) => _persona = v,
              initial: persona,
              key: ValueKey('persona-${context.l10n.localeName}')),
          input(context.l10n.workflow, (v) => _workflow = v,
              initial: workflow,
              key: ValueKey('workflow-${context.l10n.localeName}')),
          Heading(context.l10n.lenses),
          Wrap(spacing: 6, children: [
            for (final lens in caps.lenses)
              FilterChip(
                  label: Text(context.l10n.option(lens.replaceAll('_', ' '))),
                  selected: lenses.contains(lens),
                  onSelected: (v) => setState(() {
                        if (v) {
                          lenses.add(lens);
                        } else {
                          lenses.remove(lens);
                        }
                      }))
          ]),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
              decoration: InputDecoration(labelText: context.l10n.model),
              initialValue: model,
              items: [
                for (final m in caps.models)
                  DropdownMenuItem(
                      value: m, child: Text(context.l10n.option(m)))
              ],
              onChanged: (v) {
                if (v != null) {
                  model = v;
                }
              }),
          ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(context.l10n.prompts),
              children: [
                for (final f in caps.prompts)
                  DecisionEditor(f, draft, () => setState(() {}))
              ]),
          ActionButton(context.l10n.research, launch)
        ]),
        Heading(context.l10n.recent),
        if (widget.w.runs.isEmpty) Text(context.l10n.history),
        for (final run in widget.w.runs)
          Card(
              key: ValueKey(run.id),
              child: ExpansionTile(
                  title: Text(run.query),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.l10n.runSummary(
                            run.industry,
                            run.opportunityCount.toString(),
                            context.l10n.option(run.status))),
                        const SizedBox(height: 6),
                        StatusPill(context.l10n.option(run.status),
                            kind: statusKind(run.status))
                      ]),
                  children: [
                    if (run.createdAt != null)
                      Text(formatDateTime(
                          run.createdAt!.toLocal(), context.l10n.localeName,
                          join: context.l10n.atTime)),
                    Text('${run.persona} · ${context.l10n.option(run.model)}'),
                    for (final o
                        in widget.w.items.where((o) => o.runId == run.id))
                      ListTile(
                          title: Text(o.title),
                          trailing: Text(o.scores.formatted)),
                    ActionButton(context.l10n.stressRun, () async {
                      await widget.w.stressRun(run.id);
                      if (!context.mounted) return;
                      notice(context, context.l10n.stressReady);
                    })
                  ]))
      ]);
}
