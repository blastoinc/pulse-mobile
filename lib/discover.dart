import 'package:flutter/material.dart';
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
  late String industry = widget.w.demo ? 'Healthcare' : '',
      persona = widget.w.demo ? 'Clinic managers' : '',
      workflow = widget.w.demo ? 'Patient intake' : '',
      model = caps.models.first;
  Future<void> launch() async {
    if ([industry, persona, workflow].any((v) => v.trim().isEmpty) ||
        lenses.isEmpty) {
      notice(context,
          'Enter an industry, persona and workflow and select a lens.');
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
    notice(context, 'Research complete. Review Opportunities.');
  }

  @override
  Widget build(BuildContext context) => PageBody([
        const Heading('New research run'),
        Panel([
          input('Industry', (v) => industry = v, initial: industry),
          input('Persona', (v) => persona = v, initial: persona),
          input('Workflow or problem', (v) => workflow = v, initial: workflow),
          const Heading('Research lenses'),
          Wrap(spacing: 6, children: [
            for (final lens in caps.lenses)
              FilterChip(
                  label: Text(lens.replaceAll('_', ' ')),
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
              decoration: const InputDecoration(labelText: 'Blasto Core model'),
              initialValue: model,
              items: [
                for (final m in caps.models)
                  DropdownMenuItem(value: m, child: Text(m))
              ],
              onChanged: (v) {
                if (v != null) {
                  model = v;
                }
              }),
          ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Clarifying prompts'),
              children: [
                for (final f in caps.prompts)
                  DecisionEditor(f, draft, () => setState(() {}))
              ]),
          ActionButton('Run research', launch)
        ]),
        const Heading('Recent research runs'),
        if (widget.w.runs.isEmpty)
          const Text('Your research history will appear here.'),
        for (final run in widget.w.runs)
          Card(
              key: ValueKey(run.id),
              child: ExpansionTile(
                  title: Text(run.query),
                  subtitle: Text(
                      '${run.industry} · ${run.opportunityCount} opportunities · ${run.status}'),
                  children: [
                    Text('${run.persona} · ${run.model}'),
                    for (final o
                        in widget.w.items.where((o) => o.runId == run.id))
                      ListTile(
                          title: Text(o.title),
                          trailing: Text(o.scores.formatted)),
                    ActionButton('Stress-test run', () async {
                      await widget.w.stressRun(run.id);
                      if (!context.mounted) return;
                      notice(context, 'Stress tests ready in Opportunities.');
                    })
                  ]))
      ]);
}
