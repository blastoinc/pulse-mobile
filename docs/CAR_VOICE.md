# Blasto Pulse voice and car setup

## Try it on a parked phone

Open Demo Mode, then Settings → Voice & Car Mode. Select English or Español, enable auto-read and tap the microphone. Grant microphone and speech permissions, then retry if prompted. For research and risks you can also enter a topic or opportunity title before tapping the corresponding row. With an empty field the row listens for the topic or title alone.

| English | Español |
| --- | --- |
| Run market research on clinic intake | Investigar mercado sobre admisión clínica |
| Read top Pulse Score opportunities | Leer mejores oportunidades de Pulse Score |
| Read Devil's Advocate risks for Recovery queue | Leer riesgos de abogado del diablo para Recovery queue |
| Send top opportunity to Blasto Vibe | Enviar mejor oportunidad a Blasto Vibe |

Research uses the topic for industry and workflow, a generic customer persona, the first available model, all lenses and default answers. Rankings read the two highest scores. Risks use the highest-ranked matching title and run a stress test if needed. Workspace content retains its original language. **Live sending immediately requests import of the top opportunity.** Demo only previews. If a request is unconfirmed, check the workspace or Blasto Vibe before retrying.

Keep the phone workspace open. The car service and Siri reuse the phone engine. After a restart or sign-out, enter Demo Mode or sign in again. The bridge label confirms native channel registration only. It cannot verify car connection, permissions or store approval. Voice preferences store language and auto-read only. Recognition may use platform network services. Offline, try typed demo actions or read loaded rankings. Failed live requests never replay in demo.

## Apple

1. Use the signed Runner build for dev.blasto.pulseMobile. On iOS 16 or later enable Siri and check Blasto Pulse in Shortcuts. Inspect the four actions and allow Siri access when prompted. Siri supplies the dialog audio independently of auto-read. Set Siri and the app voice to the same language.
2. Try “Check Blasto Pulse”, “Run Blasto Pulse research”, “Read Blasto Pulse risks” and “Send top Blasto Pulse opportunity to Blasto Vibe”. Repeat with “Consultar Blasto Pulse”, “Investigar con Blasto Pulse”, “Leer riesgos de Blasto Pulse” and “Enviar mejor oportunidad de Blasto Pulse a Blasto Vibe”. Supply a topic or title when asked. Sending requires authentication.
3. Before distribution, review [Apple’s supported categories and entitlement request](https://developer.apple.com/carplay/). Describe the actual research workflow. Eligibility is unresolved. Only after approval, add the specific granted com.apple.developer.carplay-* entitlement to Runner, enable the matching capability for the App ID and regenerate the Codemagic provisioning profile. The wildcard is descriptive. Do not sign with it.
4. Verify the approved template set includes both lists and [voice control](https://developer.apple.com/documentation/carplay/cpvoicecontroltemplate) before enabling this scene in a release. Test a signed build with the CarPlay simulator and an authorized head unit. Verify the list appears, microphone state dismisses, cancellation releases audio and reconnecting after sign-out reveals no results.

## Android Auto and Desktop Head Unit

The AndroidX projected service uses car API level 7 or higher. [Google requires a supported category](https://developer.android.com/training/cars/apps). General research has no established category here. The service declares the template descriptor and service action only. A host may hide it until a qualifying category is identified and added to the intent filter. Do not advertise an unrelated category.

1. Install the CI build for dev.blasto.pulse_mobile, enter Demo Mode and grant microphone access from the phone. Test the phone recognizer first. Microphone routing, background capture and focus depend on the device and host.
2. Follow the [DHU instructions](https://developer.android.com/training/cars/testing/dhu). Install the Android Auto Desktop Head Unit emulator from SDK Tools. Enable Android Auto developer mode and start the head unit server. Connect a USB debugging device, authorize it and run `adb forward tcp:5277 tcp:5277`. Launch `desktop-head-unit` from the SDK extras/google/auto directory.
3. On an eligible host, open Blasto Pulse and exercise the five rows in both languages. Check short replies, muted readout, permission denial, recognition timeout, audio interruption, network loss, sign-out and reconnection.

### Google Play Auto review checklist

- Confirm eligibility, manifest category and [car quality requirements](https://developer.android.com/docs/quality-guidelines/car-app-quality) before opting in.
- Verify production host validation, signed package, launcher icon, template limits and short labels across display sizes.
- Check driver distraction, microphone disclosure and privacy declarations. Verify no credentials or transcripts enter logs or preferences.
- Provide reviewer access, demo steps and screenshots. Confirm preview-only demo behavior and verify live imports in an approved test workspace.

## Channel contract

The channel is `dev.blasto.pulse_mobile/car_voice`. Native callers request `template` or send `command` with source (carPlay, siri or androidAuto), command ID or phrase and optional topic. Flutter returns a localized template or a reply of at most two sentences and 220 UTF-16 units. Flutter pushes `updateTemplate`, awaits `listen` for a transcript and `speak` for completion, and sends `stop` on workspace disposal. GitHub Actions runs the Flutter checks. Native signing, Siri discovery and projected audio require separate device verification.
