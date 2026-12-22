# Blasto Pulse Mobile development

Read AGENTS.md and docs/SETUP.md first. Use lib/domain.dart for data and scoring, lib/server.dart for transport and preferences, and lib/workspace.dart for live and demo state. Keep server API changes synchronized with blastoinc/pulse and spec/service.json.

Do not run Flutter commands locally. GitHub Actions verifies the app on Flutter 3.47.9. Keep demo tests deterministic and independent of server credentials.

## Localization

Every PR must localize all UI and demo copy through AppLocalizations in both lib/l10n/app_en.arb and app_es.arb. Keep 100% key and placeholder parity, nonempty messages and stable wire values. Use lib/date_format.dart with the active locale for every displayed date and time. Never hardcode English dates, times or raw ISO strings. Follow spec/i18n.json and pass the automated test/i18n_test.dart checks in CI.
