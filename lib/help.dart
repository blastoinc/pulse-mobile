import 'package:flutter/material.dart';
import 'date_format.dart';
import 'help_docs.dart';
import 'labels.dart';
import 'markdown_view.dart';
import 'server.dart';
import 'theme.dart';

class HelpEntry extends StatelessWidget {
  final PulseClient? client;
  const HelpEntry(this.client, {super.key});

  @override
  Widget build(BuildContext context) => ListTile(
      leading: const Icon(Icons.help_outline),
      title: Text(context.l10n.helpTitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => HelpScreen(client))));
}

class HelpScreen extends StatelessWidget {
  final PulseClient? client;
  const HelpScreen(this.client, {super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return DefaultTabController(
        length: 2,
        child: Scaffold(
            appBar: AppBar(
                title: Text(l.helpTitle),
                bottom: TabBar(tabs: [
                  Tab(text: l.helpDocs),
                  Tab(text: l.helpAssistant)
                ])),
            body: SafeArea(
                child: _HelpTabs(client,
                    key: ValueKey((client, l.localeName))))));
  }
}

class _HelpTabs extends StatefulWidget {
  final PulseClient? client;
  const _HelpTabs(this.client, {required super.key});

  @override
  State<_HelpTabs> createState() => _HelpTabsState();
}

class _HelpTabsState extends State<_HelpTabs> {
  late final remote = widget.client?.helpDocs();
  final input = TextEditingController();
  final history = <HelpMessage>[];
  final search = TextEditingController();
  String? category;
  bool busy = false;

  @override
  void dispose() {
    search.dispose();
    input.dispose();
    super.dispose();
  }

  void open(HelpArticle article) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HelpArticleScreen(article)));
  }

  void append(HelpMessage message) {
    history.add(message);
    if (history.length > helpHistoryLimit) history.removeAt(0);
  }

  Future<void> ask() async {
    final question = limitHelpText(input.text.trim());
    if (question.isEmpty || busy) return;
    final l = context.l10n;
    final client = widget.client;
    input.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      append(HelpMessage(question));
    });
    final reply = client == null
        ? localHelp(l, question)
        : await client.askHelp(history);
    if (!mounted) return;
    setState(() {
      append(HelpMessage(reply.answer, reply));
      busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<HelpArticle>>(
      future: remote,
      builder: (context, snapshot) {
        final docs = snapshot.data ?? frozenDocs(context.l10n);
        return TabBarView(children: [reader(docs), assistant(docs)]);
      });

  Widget reader(List<HelpArticle> docs) {
    final l = context.l10n;
    final results = searchDocs(docs, search.text)
        .where((doc) => category == null || doc.category == category);
    return ListView(
        key: const PageStorageKey('guides'),
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              controller: search,
              decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search), labelText: l.helpSearch),
              onChanged: (_) => setState(() {})),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final item in <String?>{null, ...docs.map((d) => d.category)})
              ChoiceChip(
                  label: Text(item ?? l.all),
                  selected: category == item,
                  onSelected: (_) => setState(() => category = item))
          ]),
          if (results.isEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text(l.helpEmpty)),
          for (final doc in results)
            Card(
                child: ListTile(
                    title: Text(doc.title),
                    subtitle: Text(doc.summary),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(doc))),
          Text('${l.helpDocs} · ${formatDateOnly(helpVersion, l.localeName)}',
              style: Theme.of(context).textTheme.bodySmall)
        ]);
  }

  Widget bubble(HelpMessage message, List<HelpArticle> docs) {
    final theme = Theme.of(context);
    final reply = message.reply;
    return Align(
        alignment: reply == null ? Alignment.centerRight : Alignment.centerLeft,
        child: Card(
            color: reply == null ? PulseTokens.of(context).accentSoft : null,
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (reply != null && reply.aiConfigured)
                        Text([context.l10n.core, reply.provider, reply.model]
                            .whereType<String>().join(' · '),
                            style: theme.textTheme.labelMedium),
                      if (reply == null)
                        SelectableText(message.content)
                      else
                        PulseMarkdown(message.content),
                      if (reply != null)
                        Wrap(spacing: 6, children: [
                          for (final citation in reply.citations)
                            ActionChip(
                                avatar: const Icon(Icons.menu_book, size: 18),
                                label: Text(citation.title,
                                    overflow: TextOverflow.ellipsis),
                                onPressed: () => open(docs.firstWhere(
                                    (doc) => doc.id == citation.id)))
                        ])
                    ]))));
  }

  Widget assistant(List<HelpArticle> docs) {
    final l = context.l10n;
    return Column(children: [
      Expanded(
          child: ListView(
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: [
            if (history.isEmpty)
              Text(widget.client == null ? l.helpLocal : l.helpIntro),
            for (final message in history.reversed) bubble(message, docs)
          ])),
      if (busy) const LinearProgressIndicator(),
      Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
                child: TextField(
                    controller: input,
                    maxLength: helpTextLimit,
                    maxLines: 3,
                    minLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => ask(),
                    decoration: InputDecoration(labelText: l.helpAsk))),
            IconButton.filled(
                tooltip: l.helpSend,
                onPressed: busy ? null : ask,
                icon: const Icon(Icons.send_outlined))
          ]))
    ]);
  }
}

class HelpArticleScreen extends StatelessWidget {
  final HelpArticle article;
  const HelpArticleScreen(this.article, {super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Scaffold(
        appBar: AppBar(title: Text(article.category)),
        body: SafeArea(
            child: SelectionArea(
                child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(article.title, style: style.headlineSmall),
          const SizedBox(height: 12),
          Text(article.mobile, style: style.bodyLarge),
          const Divider(height: 32),
          Text(context.l10n.helpSnapshot, style: style.titleMedium),
          const SizedBox(height: 8),
          Text(article.body, style: style.bodyLarge)
        ]))));
  }
}
