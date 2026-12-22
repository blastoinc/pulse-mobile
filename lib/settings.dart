import 'package:flutter/material.dart';
import 'car_voice.dart';
import 'domain.dart';
import 'workspace.dart';

class Settings extends StatefulWidget {
  final Workspace w;
  final CarVoiceController voice;
  final ThemeMode mode;
  final ValueChanged<ThemeMode> change;
  final VoidCallback exit;
  const Settings(this.w, this.voice, this.mode, this.change, this.exit, {super.key});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late String core = str(widget.w.settings['core_url']),
      vibe = str(widget.w.settings['vibe_url']);
  late bool email = widget.w.settings['email_notifications'] == true;
  Future<void> leave() async {
    final api = widget.w.client;
    try {
      await api?.logout();
    } catch (_) {
      if (mounted) {
        notice(context,
            'Local session closed. Server logout could not be confirmed.');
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
    const labels = {
      'owner': 'Workspace owner',
      'core': 'Blasto Core',
      'vibe': 'Blasto Vibe',
      'email': 'Email delivery',
      'license': 'Valid license or trial'
    };
    return PageBody([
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
      ], selected: {
        widget.mode
      }, onSelectionChanged: (v) => widget.change(v.first)),
      Panel([
        const Heading('Setup walkthrough'),
        for (final step in w.steps)
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading:
                  Icon(step.done ? Icons.check_circle : Icons.circle_outlined),
              title: Text(labels[step.name] ?? step.name),
              subtitle: Text(step.done
                  ? 'Configured'
                  : switch (step.name) {
                      'core' => 'Offline research available',
                      'vibe' => 'Export a brief instead',
                      'email' => 'Configure email on the server',
                      _ => 'Needs attention'
                    })),
        if (!w.demo) ...[
          input('Blasto Core URL', (v) => core = v, initial: core),
          input('Blasto Vibe URL', (v) => vibe = v, initial: vibe),
          SwitchListTile(
              title: const Text('Email notifications'),
              value: email,
              onChanged: (v) => setState(() => email = v)),
          ActionButton('Save connections', () async {
            await w.loadSettings({
              'core_url': core.trim(),
              'vibe_url': vibe.trim(),
              'email_notifications': email
            });
            if (context.mounted) {
              notice(context, 'Settings updated');
            }
          })
        ]
      ]),
      Panel([
        const Heading('License'),
        Text('${license.status} · ${license.source}'),
        if (license.expiresAt != null)
          Text(
              'Expires ${license.expiresAt!.toLocal().toString().split(" ").first}')
      ]),
      Text(w.client?.baseUrl ?? 'Demo data resets when you leave.'),
      ActionButton('Switch server', leave),
      TextButton(onPressed: leave, child: const Text('Sign out'))
    ]);
  }
}
