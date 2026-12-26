# Blasto Pulse Mobile

The official Android and iOS app for [Blasto Pulse](https://pulse.blasto.dev), by Blasto Inc. It connects to [blastoinc/pulse](https://github.com/blastoinc/pulse) API v1 for problem discovery powered by Blasto Core and project handoff to Blasto Vibe.

Enter your **Blasto URL** and choose **Sign in with Blasto Core**. One login in the system auth session works across Blasto apps. **Scan QR code** can redeem a Blasto Core `blasto://qr-login` link from that same self-hosted URL. Saved accounts stay in the shared device store, so opening Pulse again restores the active account. Use **Account** to switch accounts, add another account, scan a QR code to sign in another device, or sign out. **Account → Settings → Sign out of all Blasto apps** ends the Core login everywhere. The app adds `https://` when needed and finds Pulse and Core from the customer host. There is no hosted default URL.

Email sign-in, **Initial Setup** (first owner) and **Register** stay under **More options**. Password managers can fill and save the email and password for the entered host. Setup and registration require an invite code. Without a code, choose **Need an invite? Request waitlist access** on either form. Enter your name and email. Company and use case are optional. Your request stays pending until reviewed. Once you receive a code, return to the same signup form.

Customer release builds do not offer Demo Mode on the sign-in screen. Store review builds can keep it with `--dart-define=STORE_REVIEW=true`. Debug builds still offer Demo Mode for local checks. Demo handoffs only show a preview.

The app uses the locked Blasto Inc themes: Concept 06 Iridescent Horizon in light mode and Concept 03 Dusk Atelier in dark mode. **Account → Settings → Appearance** stores `theme_preference` as System, Light or Dark. System follows the device. When you are signed in and Core profile sync is available, Pulse keeps that preference on the Core profile.

| Place | What you can do |
| --- | --- |
| Discover | Choose research lenses and a model, answer clarifying prompts, run research, and challenge an entire run. |
| Opportunities | Search, filter, inspect five scoring signals, run Devil's Advocate, manage tags and teammates, create and edit worksheets, and send briefs. |
| Account | Open Settings to check setup and licensing, configure services and email notifications, choose System, Light or Dark, and switch servers. |

See [setup and release instructions](docs/SETUP.md) and the [Blasto v5 service contract](spec/service.blastospec).

## API parity

The app uses the server's /api routes and checks api_version on JSON responses. Markdown export returns plain text. The client supports the JSON endpoints listed in the contract. Mobile search and filtering run on the accessible opportunity list.

The server rounds the weighted Pulse Score to a whole number. Pain contributes 30%, frequency and willingness to pay each contribute 20%, and market gap and build feasibility each contribute 15%.

API v1 represents saved state and workflow status through mobile conventions on shared tags. The app uses `saved` and `status:Validating`, for example. Opportunity updates clear the server's stress test, so run it again after editing. V1 returns handoff confirmation per request. It has no persistent handoff history or independent worksheet delete endpoint. Deleting an opportunity also deletes its worksheets.

## Blasto Core sign-in

The main screen offers **Sign in with Blasto Core**. The app resolves the Pulse origin from the Blasto URL, then offers Core when that server reports `sso_enabled` at `/api/auth/me` or `/api/auth/session`. The server and Core both need HTTPS. In Core, register a public client with the ID `pulse-mobile`, the app `pulse`, and `blasto-pulse://auth/callback` as both a redirect URI and a post-logout redirect URI. The app uses Authorization Code with PKCE S256 and sends the Core access token to Pulse as a bearer token.

## Voice & Car Mode

Open **Account → Settings → Voice & Car Mode** after you sign in to try English and Spanish commands, choose automatic readout and check the phone bridge. Live handoffs send immediately. See the [CarPlay, Siri and Android Auto guide](docs/CAR_VOICE.md) for shortcuts, permissions, platform eligibility and testing.
