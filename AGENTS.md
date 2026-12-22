# Blasto Pulse Mobile

Keep API models and wire requests aligned with blastoinc/pulse. Check the server service contract and route handlers before changing endpoints. Update spec/service.json and tests alongside client changes.

Keep the four workspace tabs usable in Demo Mode without network access. Preserve the warm light and dark palettes and the distinct Android and iOS identifiers. Keep credentials out of logs, preferences and fixtures.

Use Dart 3.4-compatible syntax and flutter_lints 6. Leave Flutter commands to GitHub Actions on Flutter 3.47.9. Cover domain calculations, request and response formats, and user journeys in test/.

## Localization

Every PR must localize all UI and demo copy through AppLocalizations in both lib/l10n/app_en.arb and app_es.arb. Keep 100% key and placeholder parity, nonempty messages and stable wire values. Use lib/date_format.dart with the active locale for every displayed date and time. Never hardcode English dates, times or raw ISO strings. Follow spec/i18n.json and pass the automated test/i18n_test.dart checks in CI.
