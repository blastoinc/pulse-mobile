import 'package:flutter/material.dart';
import 'labels.dart';
import 'domain.dart';
import 'markdown_view.dart';
import 'workspace.dart';

class Decisions {
  final selections = <String, List<String>>{};
  final notes = <String, String>{};
  Decisions(List<WorksheetField> fields) {
    for (final f in fields) {
      selections[f.id] = List.of(
          f is WorksheetSection && f.complete ? f.selected : f.defaults);
      notes[f.id] = f is WorksheetSection ? f.notes : '';
    }
  }
  Json get data => {'selections': selections, 'notes': notes};
}

class DecisionEditor extends StatelessWidget {
  final WorksheetField field;
  final Decisions draft;
  final VoidCallback changed;
  const DecisionEditor(this.field, this.draft, this.changed, {super.key});
  @override
  Widget build(BuildContext context) {
    final f = field;
    final selected = draft.selections[f.id]!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 12),
      Text(context.l10n.option(f.label),
          style: Theme.of(context).textTheme.titleMedium),
      Text(context.l10n
          .recommended(f.defaults.map(context.l10n.option).join(', '))),
      const SizedBox(height: 8),
      if (f.multiple)
        for (final choice in f.options)
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.option(choice)),
              value: selected.contains(choice),
              onChanged: (v) {
                if (v == true) {
                  selected.add(choice);
                } else {
                  selected.remove(choice);
                }
                changed();
              })
      else
        DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: selected.firstOrNull,
            items: [
              for (final choice in f.options)
                DropdownMenuItem(
                    value: choice, child: Text(context.l10n.option(choice)))
            ],
            onChanged: (v) {
              if (v != null) {
                draft.selections[f.id] = [v];
                changed();
              }
            }),
      input(context.l10n.notes, (v) {
        draft.notes[f.id] = v;
        changed();
      }, initial: draft.notes[f.id]!, lines: 2)
    ]);
  }
}

class Worksheets extends StatelessWidget {
  final Workspace w;
  const Worksheets(this.w, {super.key});
  @override
  Widget build(BuildContext context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Heading(context.l10n.planning),
        if (w.sheets.isEmpty) Text(context.l10n.openOpportunity),
        for (final sheet in w.sheets)
          Card(
              child: ListTile(
                  key: ValueKey('worksheet-${sheet.id}'),
                  title: Text(w.title(sheet, context.l10n)),
                  subtitle:
                      LinearProgressIndicator(value: sheet.completionPct / 100),
                  trailing: Text('${sheet.completionPct}%'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => _Plan(w, sheet)))))
      ]);
}

class _Plan extends StatefulWidget {
  final Workspace w;
  final PlanningWorksheet sheet;
  const _Plan(this.w, this.sheet);
  @override
  State<_Plan> createState() => _PlanState();
}

class _PlanState extends State<_Plan> {
  late PlanningWorksheet sheet = widget.sheet;
  late final draft = Decisions(sheet.sections);
  int index = 0;
  Future<void> apply() async {
    await widget.w.apply(sheet.id, draft.data);
    if (!mounted) return;
    setState(() => sheet = widget.w.sheets.firstWhere((s) => s.id == sheet.id));
    notice(context, context.l10n.applied);
  }

  Future<void> export() async {
    final client = widget.w.client;
    final markdown = client == null
        ? sheet.markdown(context.l10n, widget.w.title(sheet, context.l10n))
        : await client.exportWorksheet(sheet.id);
    if (!mounted) return;
    await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(context.l10n.preview),
                scrollable: true,
                content: PulseMarkdown(markdown),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(context.l10n.close))
                ]));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(context.l10n.worksheet)),
      body: SafeArea(
          child: PageBody([
        Heading(widget.w.title(sheet, context.l10n)),
        Text(context.l10n.progress(sheet.completionPct.toString())),
        LinearProgressIndicator(value: sheet.completionPct / 100),
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (i, f) in sheet.sections.indexed)
                Padding(
                    padding: const EdgeInsets.only(right: 8, top: 12),
                    child: ChoiceChip(
                        selected: i == index,
                        label:
                            Text('${i + 1}  ${context.l10n.option(f.label)}'),
                        onSelected: (_) => setState(() => index = i)))
            ])),
        if (sheet.sections.isNotEmpty)
          Panel([
            DecisionEditor(sheet.sections[index], draft, () => setState(() {}),
                key: ValueKey(index))
          ]),
        Text(context.l10n.applyAll),
        ActionButton(context.l10n.apply, apply),
        OutlinedButton(
            onPressed: exportSafe, child: Text(context.l10n.exportMarkdown)),
      ])));
  Future<void> exportSafe() async {
    try {
      await export();
    } catch (e) {
      if (mounted) {
        showFailure(context, e);
      }
    }
  }
}
