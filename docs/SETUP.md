# Set up Blasto Pulse

1. Open the app and enter your **Blasto URL**, such as `blasto.yourdomain.com`. The app adds `https://` when needed, remembers the address, and finds Blasto Pulse and Blasto Core from that host. There is no hosted default.
2. Choose **Sign in with Blasto Core** and finish in the system auth session for that Blasto URL. One sign-in works across all Blasto apps. **Scan QR code** can redeem a `blasto://qr-login` link from the same self-hosted Core. Email, **Initial Setup**, **Register**, and password reset stay under **More options**. Password managers can fill and save the email and password for that host. **Initial Setup** claims a new server. If the server needs a setup code, enter the value of `BLASTO_SETUP_CODE` that you set there. **Register** works only when the server's owner gives you an invite code. Otherwise the app says that registration is closed. Use an email address and a password of 8 to 512 characters. **Forgot Password** sends a reset request. Enter the emailed token and your new password when delivery is configured.
3. Open **Account**, then **Settings**, and review the checklist. Enter the Blasto Core and Blasto Vibe URLs and save connections. The checklist reflects server configuration. Verify reachability by running research and checking its source. The Pulse server manages integration credentials and mail delivery.
4. Enter an industry, persona and workflow in **Discover**. Select at least one lens. Expand the clarifying prompts to adjust recommendations. Review results under **Opportunities**. Offline research on the server stays separate from a local sample workspace.
5. Open a result and select **Create worksheet**. In **Opportunities**, open the new plan, jump between sections and select **Apply Decisions** to save all choices. A selection or nonblank note completes a section. **Export Markdown** shows a rendered preview of the last saved version.
6. **Send to Blasto Vibe** immediately requests import. If the server has no Blasto Vibe URL, read the rendered brief or copy the JSON bundle from the preview. Share projects only with existing teammates.

The device remembers your last successful Blasto URL and `theme_preference` through SharedPreferences. Choose **System**, **Light** (Concept 06) or **Dark** (Concept 03) in Settings. System follows the operating system. When you are signed in and Core profile sync is available, the app reads and writes `theme_preference` through Pulse. Signed-in accounts are stored as `blasto_accounts_v1` in the shared iOS Keychain group and the signature-protected Android account store, so one sign-in is available in Blasto Bots, Vibe, Pulse and Command Center. On launch, Pulse restores the active account. Open **Account** to switch accounts, add another account, scan a QR code to sign in another device, or sign out. Tokens stay out of SharedPreferences and logs. With Blasto Core, **Sign out of all Blasto apps** ends the shared login everywhere, while **Switch server** only leaves this app. If the server is unreachable, local sign-out still completes.

Customer release builds hide Demo Mode. Keep it for store review only when the build uses `--dart-define=STORE_REVIEW=true`.

## Build and verification

GitHub Actions uses Flutter 3.47.9 stable for package resolution, analysis and tests on pushes and pull requests. Keep Flutter commands in CI. The tests use local fixtures, mocked preferences and MockClient.

Codemagic builds the Android app bundle for dev.blasto.pulse_mobile and an iOS IPA for dev.blasto.pulseMobile. Configure App Store signing certificates and provisioning profiles in Codemagic. Supply CM_KEYSTORE_PATH, CM_KEYSTORE_PASSWORD, CM_KEY_ALIAS and CM_KEY_PASSWORD for Android distribution. Without a keystore, the scaffold uses debug signing. Keep signing files and secrets out of Git.

## Help & Docs

Open **Help & Docs** on the sign-in screen or in **Account**, then **Settings**. Search guides, filter by category or ask the assistant a question. Assistant replies render Markdown, including headings, lists, code, links and tables. Tap a source to open its guide. Signed-out questions stay on the device.

For AI answers, choose a provider and model in Blasto Core. In Blasto Pulse on the web, save your personal Help token and trusted Blasto Core origin under Settings / Setup. Sign in on mobile with the same account and server. The research model selector is independent of Help.

Pulse can send up to 24 recent messages of 4,000 characters each and matching documentation to Blasto Core. Keep secrets and private research out of chat. If AI or the server is unavailable, Help shows guide excerpts. Closing Help, changing language or leaving the workspace clears the mobile conversation.
