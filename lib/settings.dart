import 'package:flutter/material.dart';
import 'car_voice.dart';
import 'core_sso.dart';
import 'labels.dart';
import 'help.dart';
import 'date_format.dart';
import 'locale_controller.dart';
import 'domain.dart';
import 'theme.dart';
import 'workspace.dart';

class Settings extends StatefulWidget {
  final Workspace w;
  final CarVoiceController? voice;
  final LocaleController languages;
  final ThemeController themes;
  final void Function([String? message]) exit;
  final Future<void> Function()? signedOut;
  final Future<bool> Function(Uri) browse;
  const Settings(
      this.w, this.voice, this.languages, this.themes, this.exit,
      {super.key, this.browse = openBrowser, this.signedOut});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late String core = str(widget.w.settings['core_url']),
      vibe = str(widget.w.settings['vibe_url']);
  late bool email = widget.w.settings['email_notifications'] == true;
  bool syncing = false, leaving = false;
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
    if (leaving) return;
    setState(() => leaving = true);
    final l = context.l10n;
    final api = widget.w.client;
    final shared = api?.core != null;
    final page = api?.core?.logoutUrl;
    var ended = true;
    try {
      await api?.logout();
    } catch (_) {
      ended = false;
    }
    if (page != null) {
      try {
        // The browser holds the Core cookie that other Blasto apps share.
        ended = await widget.browse(page);
      } catch (_) {
        ended = false;
      }
    }
    if (!mounted) return;
    if (widget.signedOut != null) {
      await widget.signedOut!();
    }
    widget.exit(ended
        ? null
        : shared
            ? l.signOutUnconfirmed
            : l.logoutFailed);
  }

  /// Leaving for another server keeps the Core login of other Blasto apps.
  Future<void> switchServer() async {
    if (widget.w.client?.core == null) return leave();
    widget.exit();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.w;
    final signOut = TextButton(
          onPressed: leaving ? null : leave,
          child: Text(w.client?.core == null
              ? context.l10n.signOut
              : context.l10n.signOutEverywhere));
    final grants = w.client?.switcher;
    if (grants != null && grants.suspended) {
      final renewal = grants.renewal;
      return PageBody([
        Heading(context.l10n.billingTitle),
        Text(context.l10n.billingBody),
        if (renewal != null)
          ActionButton(context.l10n.billingRenew, () async {
            await widget.browse(renewal);
          }),
        signOut
      ]);
    }
    final license = w.license;
    final labels = {
      'owner': context.l10n.owner,
      'core': context.l10n.core,
      'vibe': context.l10n.vibe,
      'email': context.l10n.delivery,
      'license': context.l10n.validLicense
    };
    return PageBody([
      HelpEntry(w.client),
      ListenableBuilder(
          listenable: widget.voice!,
          builder: (context, child) => ListTile(
              leading: const Icon(Icons.record_voice_over_outlined),
              title: Text(widget.voice!.title),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CarVoiceModeScreen(widget.voice!))))),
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
      ListenableBuilder(
          listenable: widget.themes,
          builder: (context, child) => SegmentedButton<String>(segments: [
                ButtonSegment(
                    value: 'system', label: Text(context.l10n.system)),
                ButtonSegment(value: 'light', label: Text(context.l10n.light)),
                ButtonSegment(value: 'dark', label: Text(context.l10n.dark))
              ], selected: {
                widget.themes.preference
              }, onSelectionChanged: (v) => widget.themes.select(v.first))),
      ExpansionTile(
        title: Text(context.l10n.walkthrough),
        maintainState: true,
        children: [
          Panel([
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
        ],
      ),
      Panel([
        Heading(context.l10n.license),
        Wrap(spacing: 8, runSpacing: 8, children: [
          StatusPill(context.l10n.option(license.status),
              kind: statusKind(license.status)),
          StatusPill(context.l10n.option(license.source),
              kind: statusKind(license.source))
        ]),
        if (license.expiresAt != null)
          Text(context.l10n.expires(formatDate(
              license.expiresAt!.toLocal(), context.l10n.localeName)))
      ]),
      Text(w.client?.baseUrl ?? context.l10n.resetDemo),
      ActionButton(context.l10n.switchServer, switchServer),
      signOut
    ]);
  }
}
