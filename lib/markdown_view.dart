import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'labels.dart';
import 'theme.dart';
import 'workspace.dart';

const markdownLinkSchemes = {'http', 'https', 'mailto'};

Uri? markdownLink(String? href) {
  final uri = Uri.tryParse(href?.trim() ?? '');
  if (uri == null || !markdownLinkSchemes.contains(uri.scheme)) return null;
  return uri;
}

Future<void> openMarkdownLink(BuildContext context, String? href,
    {Future<bool> Function(Uri uri)? launch}) async {
  final uri = markdownLink(href);
  if (uri == null) return;
  final error = context.l10n.cannotOpenLink;
  var opened = false;
  try {
    opened = await (launch ??
        (uri) => launchUrl(uri, mode: LaunchMode.externalApplication))(uri);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) notice(context, error);
}

class PulseMarkdown extends StatelessWidget {
  final String data;
  final Future<bool> Function(Uri uri)? launch;
  const PulseMarkdown(this.data, {super.key, this.launch});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = PulseTokens.of(context);
    final body = theme.textTheme.bodyMedium ?? const TextStyle();
    final code = body.copyWith(
        fontFamily: 'monospace',
        backgroundColor: tokens.sunken,
        color: tokens.ink);
    return MarkdownBody(
        key: const ValueKey('pulse-markdown'),
        data: data,
        selectable: true,
        softLineBreak: true,
        onTapLink: (text, href, title) =>
            openMarkdownLink(context, href, launch: launch),
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
            p: body.copyWith(color: tokens.ink),
            h1: theme.textTheme.headlineSmall?.copyWith(color: tokens.ink),
            h2: theme.textTheme.titleLarge?.copyWith(color: tokens.ink),
            h3: theme.textTheme.titleMedium?.copyWith(color: tokens.ink),
            h4: theme.textTheme.titleSmall?.copyWith(color: tokens.ink),
            h5: theme.textTheme.titleSmall?.copyWith(color: tokens.ink),
            h6: theme.textTheme.labelLarge?.copyWith(color: tokens.ink),
            em: body.copyWith(fontStyle: FontStyle.italic, color: tokens.ink),
            strong: body.copyWith(fontWeight: FontWeight.w700, color: tokens.ink),
            del: body.copyWith(
                decoration: TextDecoration.lineThrough, color: tokens.muted),
            a: body.copyWith(
                color: tokens.accent, decoration: TextDecoration.underline),
            code: code,
            blockquote: body.copyWith(color: tokens.muted),
            blockquoteDecoration: BoxDecoration(
                color: tokens.alt,
                border: Border(
                    left: BorderSide(color: tokens.accent, width: 3))),
            blockquotePadding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            codeblockDecoration: BoxDecoration(
                color: tokens.sunken,
                borderRadius: BorderRadius.circular(pulseRadiusInput),
                border: Border.all(color: tokens.line)),
            codeblockPadding: const EdgeInsets.all(12),
            listBullet: body.copyWith(color: tokens.ink),
            tableHead: body.copyWith(fontWeight: FontWeight.w700, color: tokens.ink),
            tableBody: body.copyWith(color: tokens.ink),
            tableBorder: TableBorder.all(color: tokens.line),
            tableCellsPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            tableHeadCellsDecoration: BoxDecoration(color: tokens.alt),
            horizontalRuleDecoration:
                BoxDecoration(border: Border(top: BorderSide(color: tokens.line))),
            blockSpacing: 10));
  }
}
