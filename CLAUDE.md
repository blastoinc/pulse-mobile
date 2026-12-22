# Blasto Pulse Mobile development

Read AGENTS.md and docs/SETUP.md first. Use lib/domain.dart for data and scoring, lib/server.dart for transport and preferences, and lib/workspace.dart for live and demo state. Keep server API changes synchronized with blastoinc/pulse and spec/service.json.

Do not run Flutter commands locally. GitHub Actions verifies the app on Flutter 3.47.9. Keep demo tests deterministic and independent of server credentials.
