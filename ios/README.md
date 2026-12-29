# told. for iPhone

Native SwiftUI, iOS 18+, Xcode 16+. The full app uses the live backend. The Debug listening lab plays six bundled ElevenLabs clips offline.

## Run the iPhone Simulator

Install full Xcode and an iOS 18 or newer simulator runtime on macOS. Run commands from the repository root. This project was tested with Xcode 16.0 and an iPhone 16 Pro running iOS 18.0.

**Fastest route in Xcode.** Open `ios/Told.xcodeproj`, select the **Told** scheme and an iPhone simulator. Choose Product → Scheme → Edit Scheme → Run → Arguments. Add and enable `--listening-lab` under Arguments Passed On Launch. Use Debug and press ⌘R. No Docker, keys or sign-in are needed. Uncheck the argument and run again to return to the full app. For a visual preview open `Told/Features/ListeningLab.swift` in Xcode and enable Editor → Canvas.

**Terminal route.** List available devices, then set the ID in the same terminal for the commands below. The example ID belongs to Josef’s Mac. Substitute the UUID from your own list on another Mac.

```sh
xcodebuild -version
xcrun simctl list devices available
TOLD_SIM=DC195E5A-BC6E-4F97-9578-D4355A176225
xcrun simctl bootstatus "$TOLD_SIM" -b
open -a Simulator
```

The bootstatus command boots a stopped device and waits until it is ready. If several windows are open, select the matching iPhone in Simulator. Build and install the app, then launch directly into the lab.

```sh
xcodebuild -project ios/Told.xcodeproj -scheme Told -configuration Debug \
  -destination "platform=iOS Simulator,id=$TOLD_SIM" \
  -derivedDataPath /tmp/told-lab-build CODE_SIGN_IDENTITY=- build
xcrun simctl install "$TOLD_SIM" /tmp/told-lab-build/Build/Products/Debug-iphonesimulator/Told.app
xcrun simctl launch --terminate-running-process "$TOLD_SIM" com.toldai.preview --listening-lab
```

You should see “Where does a search go?” Select a story from the top right, play Take A and switch to Take B. Each take starts at the beginning. Rebuild and reinstall after changing Swift or bundled audio. For an already installed build, repeat only the launch command. Reinstalling over the existing app preserves its data.

**Full app.** Complete the configuration below first. For local Debug use `TOLD_API_URL = http:/$()/localhost:8080` in `ios/Config/Local.xcconfig`. Rebuild and reinstall if you changed that file. Start Docker Desktop, then run the following in the same terminal.

```sh
docker compose up -d --build
curl -fsS http://localhost:8080/ready
xcrun simctl launch --terminate-running-process "$TOLD_SIM" com.toldai.preview
```

Expect a ready status before launching. Sign in if prompted. Pull down on Home to refresh, play a story, then try a typed question before testing the microphone. Live requests may spend provider credits. In Debug you can also open **You → Listening lab**. To stop the local backend when finished, use `docker compose stop`.

**Troubleshooting and logs**

- If no devices appear, check `xcode-select -p` points inside Xcode.app and install a simulator runtime in Xcode settings. Choose an available device UUID for the installed runtime.
- If the lab opens unexpectedly, remove the scheme argument or relaunch without it. If you see sign-in instead of the lab, verify the build configuration is Debug.
- If voice input fails, check the Mac microphone permission for Simulator, the simulated iPhone’s permission for told. and the selected audio input. Typed questions use the same answer pipeline after transcription.
- If login fails to save securely, check the signing guidance below. Avoid uninstalling or erasing the simulator as a first step.
- For timing, run either command below in a separate terminal. Set TOLD_SIM there too for the iOS logs. Stop log streaming with Control-C.

```sh
docker compose logs -f --tail 200 api
xcrun simctl spawn "$TOLD_SIM" log stream --level info --predicate 'subsystem == "com.toldai.preview" AND category == "Timing"'
```

## Configure

1. Follow [backend deployment](../docs/backend/DEPLOYMENT.md).
2. Copy `ios/Config/Local.xcconfig.example` to `ios/Config/Local.xcconfig`.
3. Set the HTTPS API URL, Supabase URL, and Supabase **publishable** key. Preserve the `https:/$()/` syntax: xcconfig treats a literal double slash as a comment.
4. Open `ios/Told.xcodeproj`, select Told and an iPhone simulator, then Run.

Never put service-role, OpenAI, or ElevenLabs secrets in the app. Tokens are stored in Keychain. The signed-in profile, downloaded edition, audio, and paused timeline are cached locally; signing out clears them. Source URLs open in the system browser.

Debug builds default to email-and-password sign-in for confirmed test accounts while SMTP is pending. Use the credentials in the ignored local `backend/.env.test-account` file. This is real Supabase authentication and the same backend/session flow; passwords are not stored by the app. “Use an email code” switches back to OTP. Release builds contain only the email-code interface and exclude the password-login implementation. Keep Docker running (`docker compose up -d`) when the simulator uses `localhost:8080`.

For a device/archive, choose your signing team and a unique bundle identifier (the checked-in development identifier is `com.toldai.preview`). Configure the public connection settings for Release as well. App Store icon, privacy disclosures, distribution signing, and store metadata remain account/release setup tasks.

## Flows

- Real email OTP → interests → daily five.
- Ask records up to 60 seconds, transcribes, researches, and inserts a narrated answer. The adjacent message button opens typed input.
- Follow-up questions cut the active answer at the current position and insert another deep dive. Scrubbing uses one timeline; completed answers hold briefly before narration continues.
- Ask tab starts a sourced episode from a typed or spoken question.
- Profile saves interests, optional location, playback speed, and separate v4/v4 Turbo preferences for briefings and answers. English is the first supported language. Location is saved but does not yet filter the shared daily edition.
- Account deletion removes authentication and personal database records, plus personal generated audio. Shared daily audio is not owned by one account.

## Build and test

From the repository root:

```sh
xcodebuild -project ios/Told.xcodeproj -scheme Told \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  -derivedDataPath /tmp/told-derived test CODE_SIGN_IDENTITY=-
```

Unit tests inject test repositories and audio from the **test bundle**. UI tests cover signed-out layouts without bypassing authentication. Paid authenticated journeys are covered by the deployment smoke checklist after credentials are configured.

Keep simulator code signing enabled: the ad-hoc identity above lets Xcode supply the simulated application identifier required for Keychain access. Do not install a build made with `CODE_SIGNING_ALLOWED=NO` for live sign-in testing. The Keychain persistence test exercises real secure storage with an isolated test account name.

`ruby ios/scripts/generate_project.rb` regenerates the checked-in project when adding files (requires the `xcodeproj` Ruby gem). Keep project changes in that script. `--dark` and `--large-type` are layout-check launch arguments; neither changes service behavior.

## Code map

- `Models/Domain.swift`: transport-independent Codable models and timeline segments.
- `Services/Repositories.swift`: injected auth/news/profile interfaces and local cache.
- `Services/LiveBackend.swift`: Supabase OTP/refresh, Keychain, authenticated job API, private audio download.
- `Services/MicrophoneRecorder.swift`: native permission, AAC recording and cleanup.
- `Services/PlaybackController.swift`: queue, continuous timeline, branches, seek, speed, checkpoints and audio interruptions.
- `App/AppModel.swift`: composition, profile/feed coordination and question lifecycle.
- `Features/`: sign-in, onboarding, Home, player, Ask and profile.

See [verification and remaining device checks](../docs/backend/VERIFICATION.md).
