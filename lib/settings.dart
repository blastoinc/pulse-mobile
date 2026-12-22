import 'package:flutter/material.dart';
<<<<<<< HEAD
import 'car_voice.dart';
=======
import 'labels.dart';
import 'date_format.dart';
import 'locale_controller.dart';
>>>>>>> origin/main
import 'domain.dart';
import 'workspace.dart';

class Settings extends StatefulWidget {
  final Workspace w;
<<<<<<< HEAD
  final CarVoiceController voice;
  final ThemeMode mode;
  final ValueChanged<ThemeMode> change;
  final VoidCallback exit;
  const Settings(this.w, this.voice, this.mode, this.change, this.exit, {super.key});
=======
  final LocaleController languages;
  final ThemeMode mode;
  final ValueChanged<ThemeMode> change;
  final VoidCallback exit;
  const Settings(this.w, this.languages, this.mode, this.change, this.exit,
      {super.key});
>>>>>>> origin/main
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late String core = str(widget.w.settings['core_url']),
      vibe = str(widget.w.settings['vibe_url']);
  late bool email = widget.w.settings['email_notifications'] == true;
  bool syncing = false;
  Future<void> select(String? language) async {
    if (language == null) return;
    setState(() => syncing = true);
    try {
      await widget.languages.select(language);
    } catch (_) {
      if (mounted) notice(context, context.l10n.syncFailed);
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> leave() async {
    final api = widget.w.client;
    try {
      await api?.logout();
    } catch (_) {
      if (mounted) {
        notice(context, context.l10n.logoutFailed);
      }
    } finally {
      if (mounted) {
        widget.exit();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    final license = w.license;
    final labels = {
      'owner': context.l10n.owner,
      'core': context.l10n.core,
      'vibe': context.l10n.vibe,
      'email': context.l10n.delivery,
      'license': context.l10n.validLicense
    };
    return PageBody([
<<<<<<< HEAD
      ListenableBuilder(
          listenable: widget.voice,
          builder: (context, child) => ListTile(
              leading: const Icon(Icons.record_voice_over_outlined),
              title: Text(widget.voice.title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CarVoiceModeScreen(widget.voice))))),
      const Heading('Appearance'),
      SegmentedButton<ThemeMode>(segments: const [
        ButtonSegment(value: ThemeMode.system, label: Text('System')),
        ButtonSegment(value: ThemeMode.light, label: Text('Light')),
        ButtonSegment(value: ThemeMode.dark, label: Text('Dark'))
=======
      DropdownButtonFormField<String>(
        decoration: InputDecoration(labelText: context.l10n.language),
        initialValue: widget.languages.preference ?? 'system',
        items: [
          DropdownMenuItem(
              value: 'system', child: Text(context.l10n.systemDefault)),
          DropdownMenuItem(value: 'en', child: Text(context.l10n.english)),
          DropdownMenuItem(value: 'es', child: Text(context.l10n.spanish)),
        ],
        onChanged: syncing ? null : select,
      ),
      Heading(context.l10n.appearance),
      SegmentedButton<ThemeMode>(segments: [
        ButtonSegment(
            value: ThemeMode.system, label: Text(context.l10n.system)),
        ButtonSegment(value: ThemeMode.light, label: Text(context.l10n.light)),
        ButtonSegment(value: ThemeMode.dark, label: Text(context.l10n.dark))
>>>>>>> origin/main
      ], selected: {
        widget.mode
      }, onSelectionChanged: (v) => widget.change(v.first)),
      Panel([
        Heading(context.l10n.walkthrough),
        for (final step in w.steps)
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  Icon(step.done ? Icons.check_circle : Icons.circle_outlined),
              title: Text(labels[step.name] ?? step.name),
              subtitle: Text(step.done
                  ? context.l10n.configured
                  : switch (step.name) {
                      'core' => context.l10n.offlineResearch,
                      'vibe' => context.l10n.exportInstead,
                      'email' => context.l10n.configureEmail,
                      _ => context.l10n.attention
                    })),
        if (!w.demo) ...[
          input(context.l10n.coreUrl, (v) => core = v, initial: core),
          input(context.l10n.vibeUrl, (v) => vibe = v, initial: vibe),
          SwitchListTile(
              title: Text(context.l10n.notifications),
              value: email,
              onChanged: (v) => setState(() => email = v)),
          ActionButton(context.l10n.saveConnections, () async {
            await w.loadSettings({
              'core_url': core.trim(),
              'vibe_url': vibe.trim(),
              'email_notifications': email
            });
            if (context.mounted) {
              notice(context, context.l10n.updated);
            }
          })
        ]
      ]),
      Panel([
        Heading(context.l10n.license),
        Text(
            '${context.l10n.option(license.status)} · ${context.l10n.option(license.source)}'),
        if (license.expiresAt != null)
          Text(context.l10n.expires(formatDate(
              license.expiresAt!.toLocal(), context.l10n.localeName)))
      ]),
      Text(w.client?.baseUrl ?? context.l10n.resetDemo),
      ActionButton(context.l10n.switchServer, leave),
      TextButton(onPressed: leave, child: Text(context.l10n.signOut))
    ]);
  }
}
