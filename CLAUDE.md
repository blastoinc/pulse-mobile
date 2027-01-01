# Blasto Pulse Mobile development

Read AGENTS.md and docs/SETUP.md first. Use lib/domain.dart for data and scoring, lib/server.dart for transport and preferences, and lib/workspace.dart for live and demo state. Keep server API changes synchronized with blastoinc/pulse and spec/service.blastospec.

Do not run Flutter commands locally. GitHub Actions verifies the app on Flutter 3.47.9. Keep demo tests deterministic and independent of server credentials.

Use Concept 06 light and Concept 03 dark from blastoinc/branding. Persist theme_preference as system, light or dark and sync it through GET and PUT /api/profile/theme when Core profile sync is available.

Follow navigation.signup in spec/service.blastospec for new accounts. Offer the optional Setup code on Initial Setup when the server asks for it, and send it as setup_code and invite_code so older servers work. On Register, ask for the server owner's invite code, or say that registration is closed. Pulse checks every code. Keep sign-in unchanged. Keep codes in memory only.

Keep Apple CarPlay, Siri AppIntents, Android Auto and Voice & Car Mode in parity for research, Pulse Score rankings, Devil's Advocate risks and Blasto Vibe handoff. Require English (en) and Spanish (es) prompts, shortcuts, labels and replies. Keep replies within 220 characters and two sentences. Preserve preview-only demo handoffs and workspace isolation. Update docs/CAR_VOICE.md, spec/service.blastospec and test/car_voice_test.dart together.

## Blasto Core sign-in

Keep the OIDC client in lib/core_sso.dart and follow core_sso in spec/service.blastospec. Offer it only when the server reports sso_enabled. Use the system browser, PKCE S256 and blasto-pulse://auth/callback, declared in Info.plist and AndroidManifest.xml. Keep the live Core session in memory, persist shared accounts as blasto_accounts_v1, and send the access token only to the Pulse server. Sign-out must end the Core session in every Blasto app. Keep password sign-in working with and without Core. Update test/core_sso_test.dart with every change.

## Localization

Every PR must localize all UI and demo copy through AppLocalizations in both lib/l10n/app_en.arb and app_es.arb. Keep 100% key and placeholder parity, nonempty messages and stable wire values. Use lib/date_format.dart with the active locale for every displayed date and time. Never hardcode English dates, times or raw ISO strings. Follow spec/i18n.blastospec and pass the automated test/i18n_test.dart checks in CI.

## Help & Docs

Keep helpVersion, the six stable article IDs and both ARB snapshots aligned with blastoinc/pulse src/help.ts and its locale catalogs. Keep mobile instructions separate from web steps. Route authenticated Help through Pulse. Keep signed-out help local and chat history in memory only. Update spec/service.blastospec and test/help_test.dart with contract changes.

## Customer releases

Follow the `compiled-only-distribution` invariant in [spec/service.blastospec](spec/service.blastospec) for every customer release.
