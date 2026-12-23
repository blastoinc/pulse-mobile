# Blasto Pulse Mobile

The official Android and iOS app for [Blasto Pulse](https://pulse.blasto.dev), by Blasto Inc. It connects to [blastoinc/pulse](https://github.com/blastoinc/pulse) API v1 for problem discovery powered by Blasto Core and project handoff to Blasto Vibe.

Existing users can **Sign in** with email and password. **Initial Setup** (first owner) and **Register** require an invite code. Without a code, choose **Need an invite? Request waitlist access** on either form. Enter your name and email. Company and use case are optional. Your request stays pending until reviewed. Once you receive a code, return to the same signup form.

Choose **Demo Mode** on the sign-in screen to explore a logistics workspace without a server. Run a second study with the prefilled clinic intake example. Demo edits last until you leave the workspace. Demo handoffs only show a preview.

| Tab | What you can do |
| --- | --- |
| Discover | Choose research lenses and a model, answer clarifying prompts, run research, and challenge an entire run. |
| Opportunities | Search, filter, inspect five scoring signals, run Devil's Advocate, manage tags and teammates, create plans, and send briefs. |
| Worksheets | Review recommended choices, add notes, apply decisions, and copy saved Markdown. |
| Settings | Check setup and licensing, configure services and email notifications, choose a theme, and switch servers. |

See [setup and release instructions](docs/SETUP.md) and the [Blasto v5 service contract](spec/service.blastospec).

## API parity

The app uses the server's /api routes and checks api_version on JSON responses. Markdown export returns plain text. The client supports the JSON endpoints listed in the contract. Mobile search and filtering run on the accessible opportunity list.

The server rounds the weighted Pulse Score to a whole number. Pain contributes 30%, frequency and willingness to pay each contribute 20%, and market gap and build feasibility each contribute 15%.

API v1 represents saved state and workflow status through mobile conventions on shared tags. The app uses `saved` and `status:Validating`, for example. Opportunity updates clear the server's stress test, so run it again after editing. V1 returns handoff confirmation per request. It has no persistent handoff history or independent worksheet delete endpoint. Deleting an opportunity also deletes its worksheets.

## Voice & Car Mode

Open **Settings → Voice & Car Mode** in Demo Mode to try English and Spanish commands, choose automatic readout and check the phone bridge. Live handoffs send immediately. See the [CarPlay, Siri and Android Auto guide](docs/CAR_VOICE.md) for shortcuts, permissions, platform eligibility and testing.
