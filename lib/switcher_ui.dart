import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'app_switcher.dart';
import 'labels.dart';

bool _dark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color _muted(BuildContext context) =>
    _dark(context) ? const Color(0xffa9a79d) : const Color(0xff5b5c53);

TextStyle _label(BuildContext context, double size, {bool active = true}) =>
    TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
        fontVariations: [ui.FontVariation('wght', active ? 600 : 500)],
        color:
            _dark(context) ? const Color(0xfff7f6f2) : const Color(0xff1f1e1d));

Widget _icon(BuildContext context, String id) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5.25),
        border: _dark(context)
            ? Border.all(color: const Color.fromRGBO(169, 167, 157, 0.70))
            : null),
    child: Image.asset('assets/repo-icons/$id-512.png',
        width: 24, height: 24, excludeFromSemantics: true));

ButtonStyle _style(BuildContext context,
    {bool pill = false, bool active = false}) {
  final dark = _dark(context);
  return TextButton.styleFrom(
          minimumSize: Size(48, pill ? 48 : 56),
          padding: pill
              ? const EdgeInsets.fromLTRB(8, 0, 12, 0)
              : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          backgroundColor: active
              ? (dark ? const Color(0xff2e2521) : const Color(0xfffff1e6))
              : null,
          shape: pill
              ? const StadiumBorder()
              : RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)))
      .copyWith(
          overlayColor: WidgetStatePropertyAll(
              dark ? const Color(0x1af7f6f2) : const Color(0x1a1f1e1d)),
          side: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.focused)
                  ? BorderSide(
                      color: Theme.of(context).colorScheme.primary, width: 2)
                  : BorderSide.none));
}

class SwitcherTitle extends StatelessWidget {
  final AppSwitcher? switcher;
  const SwitcherTitle(this.switcher, {super.key});

  @override
  Widget build(BuildContext context) {
    final grants = switcher;
    if (grants == null) {
      return _staticMark(context);
    }
    return ListenableBuilder(
        listenable: grants,
        builder: (context, child) {
          if (grants.apps.length <= 1) {
            return _staticMark(context);
          }
          return Semantics(
              label: context.l10n.switcher_aria_label,
              child: TextButton(
                  style: _style(context, pill: true),
                  onPressed: () => _show(context, grants),
                  child: _mark(context, true)));
        });
  }

  Widget _staticMark(BuildContext context) => Padding(
      padding: const EdgeInsets.only(left: 8), child: _mark(context, false));

  Widget _mark(BuildContext context, bool interactive) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        _icon(context, 'pulse'),
        const SizedBox(width: 8),
        Flexible(
            child: Text(context.l10n.appTitle,
                style: _label(context, 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis)),
        if (interactive) ...[
          const SizedBox(width: 8),
          Icon(Icons.keyboard_arrow_down, size: 16, color: _muted(context))
        ]
      ]);

  Future<void> _show(BuildContext context, AppSwitcher grants) async {
    if (grants.apps.length <= 1) {
      return;
    }
    final selected = await showModalBottomSheet<EntitledApp>(
        context: context,
        barrierLabel: context.l10n.switcher_close,
        barrierColor:
            _dark(context) ? const Color(0x8f000000) : const Color(0x661f1e1d),
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
        constraints: const BoxConstraints(maxWidth: 480),
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : const AnimationStyle(duration: Duration(milliseconds: 240)),
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => ListenableBuilder(
            listenable: grants,
            builder: (context, child) {
              if (grants.apps.length <= 1) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted &&
                      ModalRoute.of(context)?.isCurrent == true) {
                    Navigator.pop(context);
                  }
                });
                return const SizedBox.shrink();
              }
              return _sheet(context, grants.apps);
            }));
    if (!context.mounted || selected == null || selected.current) {
      return;
    }
    final opened = await grants.open(selected);
    if (!opened && context.mounted && grants.apps.contains(selected)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.switcher_error)));
    }
  }

  Widget _sheet(BuildContext context, List<EntitledApp> apps) => SafeArea(
      top: false,
      child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
                child: Container(
                    width: 32,
                    height: 4,
                    decoration: ShapeDecoration(
                        color: _muted(context), shape: const StadiumBorder()))),
            const SizedBox(height: 8),
            Semantics(
                header: true,
                child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(context.l10n.switcher_sheet_title,
                        style: _label(context, 16)))),
            for (final app in apps)
              Semantics(
                  selected: app.current,
                  label:
                      app.current ? context.l10n.switcher_current_badge : null,
                  child: TextButton(
                      style: _style(context, active: app.current),
                      onPressed: () => Navigator.pop(context, app),
                      child: Row(children: [
                        _icon(context, app.id),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(app.name,
                                style:
                                    _label(context, 16, active: app.current))),
                        if (app.current)
                          Icon(Icons.check,
                              size: 20,
                              color: Theme.of(context).colorScheme.primary)
                      ])))
          ])));
}
