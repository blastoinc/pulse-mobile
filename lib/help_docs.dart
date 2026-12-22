import 'domain.dart';
import 'l10n/app_localizations.dart';

const helpVersion = '2026-12-22';
const helpHistoryLimit = 24;
const helpTextLimit = 4000;

typedef HelpCitation = ({String id, String title, String category});

class HelpArticle {
  final String id, title, category, summary, body, keywords, mobile;
  const HelpArticle(this.id, this.title, this.category, this.summary, this.body,
      this.keywords, this.mobile);

  HelpCitation get citation => (id: id, title: title, category: category);
}

List<HelpArticle> frozenDocs(AppLocalizations l) => [
      HelpArticle('start', l.helpStartTitle, l.helpStartCategory,
          l.helpStartSummary, l.helpStartBody,
          l.helpStartKeywords, l.helpStartMobile),
      HelpArticle('core', l.helpCoreTitle, l.helpCoreCategory,
          l.helpCoreSummary, l.helpCoreBody,
          l.helpCoreKeywords, l.helpCoreMobile),
      HelpArticle('signals', l.helpSignalsTitle, l.helpSignalsCategory,
          l.helpSignalsSummary, l.helpSignalsBody,
          l.helpSignalsKeywords, l.helpSignalsMobile),
      HelpArticle('worksheets', l.helpWorksheetsTitle, l.helpWorksheetsCategory,
          l.helpWorksheetsSummary, l.helpWorksheetsBody,
          l.helpWorksheetsKeywords, l.helpWorksheetsMobile),
      HelpArticle('apps', l.helpAppsTitle, l.helpAppsCategory,
          l.helpAppsSummary, l.helpAppsBody,
          l.helpAppsKeywords, l.helpAppsMobile),
      HelpArticle('support', l.helpSupportTitle, l.helpSupportCategory,
          l.helpSupportSummary, l.helpSupportBody,
          l.helpSupportKeywords, l.helpSupportMobile),
    ];

// Keep the mobile instructions and stable order even on a live server.
List<HelpArticle> readDocs(Json data, List<HelpArticle> frozen) {
  final articles = rows(data['articles']);
  if (data['app_version'] != helpVersion || articles.length != frozen.length) {
    return frozen;
  }
  final result = <HelpArticle>[];
  for (final local in frozen) {
    final row = articles.where((a) => a['id'] == local.id).firstOrNull;
    if (row == null) return frozen;
    final fields = ['title', 'category', 'summary', 'body']
        .map((key) => str(row[key]).trim())
        .toList();
    final keywords = strings(row['keywords']);
    if (fields.any((s) => s.isEmpty) || keywords.isEmpty) return frozen;
    result.add(HelpArticle(local.id, fields[0], fields[1], fields[2],
        fields[3], keywords.join(', '), local.mobile));
  }
  return result;
}

class HelpAnswer {
  final String answer;
  final List<HelpCitation> citations;
  final bool aiConfigured;
  final String? provider, model;
  const HelpAnswer(this.answer, this.citations,
      {this.aiConfigured = false, this.provider, this.model});

  factory HelpAnswer.fromJson(Json data) {
    final answer = str(data['answer']).trim();
    if (answer.isEmpty || data['ai_configured'] is! bool) {
      throw const FormatException();
    }
    return HelpAnswer(limitHelpText(answer), [
      for (final row in rows(data['citations']))
        (
          id: str(row['id']),
          title: str(row['title']),
          category: str(row['category'])
        )
    ],
        aiConfigured: data['ai_configured'] == true,
        provider: data['provider'] is String ? str(data['provider']) : null,
        model: data['model'] is String ? str(data['model']) : null);
  }
}

class HelpMessage {
  final String content;
  final HelpAnswer? reply;
  const HelpMessage(this.content, [this.reply]);

  Json toJson() => {
        'role': reply == null ? 'user' : 'assistant',
        'content': limitHelpText(content.trim())
      };
}

// Pulse counts UTF-16 units. Avoid cutting through a surrogate pair.
String limitHelpText(String text) {
  if (text.length <= helpTextLimit) return text;
  final last = text.codeUnitAt(helpTextLimit - 1);
  return text.substring(0,
      last >= 0xd800 && last <= 0xdbff ? helpTextLimit - 1 : helpTextLimit);
}

String _fold(String value) => value.toLowerCase()
    .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i')
    .replaceAll('ó', 'o').replaceAll(RegExp('[úü]'), 'u');

final _stop = ('a an and are can do does for from how i in is it my of on the to '
    'what where with you your al como con cual de del donde el en es la las '
    'lo los me mi o para por puedo que se su un una y').split(' ').toSet();

List<HelpArticle> searchDocs(List<HelpArticle> docs, String query) {
  final terms = _fold(query).split(RegExp('[^a-zñ0-9]+'))
      .where((word) => word.isNotEmpty && !_stop.contains(word)).toSet();
  if (terms.isEmpty) return docs;
  final scores = <HelpArticle, int>{};
  for (final doc in docs) {
    final title = _fold(doc.title);
    final tags = _fold('${doc.category} ${doc.keywords}');
    final text = _fold('${doc.summary} ${doc.body} ${doc.mobile}');
    var score = 0;
    for (final term in terms) {
      if (title.contains(term)) score += 5;
      if (tags.contains(term)) score += 3;
      if (text.contains(term)) score++;
    }
    if (score > 0) scores[doc] = score;
  }
  return scores.keys.toList()..sort((a, b) => scores[b]!.compareTo(scores[a]!));
}

HelpAnswer localHelp(AppLocalizations l, String question) {
  final docs = frozenDocs(l);
  final matches = searchDocs(docs, question);
  final sources = (matches.isEmpty ? docs : matches).take(2);
  return HelpAnswer([
    l.helpExcerpts,
    for (final doc in sources)
      '${doc.title}\n${doc.mobile}\n${doc.body.split('\n').first}'
  ].join('\n\n'), [for (final doc in sources) doc.citation]);
}
