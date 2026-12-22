# Blasto Pulse Mobile development

Read AGENTS.md and docs/SETUP.md first. Use lib/domain.dart for data and scoring, lib/server.dart for transport and preferences, and lib/workspace.dart for live and demo state. Keep server API changes synchronized with blastoinc/pulse and spec/service.json.

Do not run Flutter commands locally. GitHub Actions verifies the app on Flutter 3.47.9. Keep demo tests deterministic and independent of server credentials.

Keep Apple CarPlay, Siri AppIntents, Android Auto and Voice & Car Mode in parity for research, Pulse Score rankings, Devil's Advocate risks and Blasto Vibe handoff. Require English (en) and Spanish (es) prompts, shortcuts, labels and replies. Keep replies within 220 characters and two sentences. Preserve preview-only demo handoffs and workspace isolation. Update docs/CAR_VOICE.md, spec/service.json and test/car_voice_test.dart together.
