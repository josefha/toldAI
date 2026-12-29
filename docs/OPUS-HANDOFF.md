# told. | Handoff to Claude Opus

Start with the [listening plan](LISTENING-PLAN.md). The user likes the existing SwiftUI concept and wants engaging narration and fast spontaneous questions before investing in daily sync and sourcing. Keep the existing app. The latest work finishes the first controlled listening comparison. The production speech pipeline still behaves as it did at `5d08695`. The user has yet to select a preferred take.

## Start here

1. Audition both takes of “The quiet after snowfall”. Ask which sounds more conversational and where attention drops. Then compare the other two. Preserve these recordings as a baseline.
2. While awaiting preference, measure a real contextual interruption, a general explanation and a fresh lookup using the same account and voice. Include a run during daily generation. Capture time from Finish & Ask through actual player start. Keep a typed baseline to isolate transcription. Use the same questions when comparing changes.
3. Build the first fast path behind a switch. Start with one contextual question against an existing story. Keep validated text and Eryn constant while changing delivery. Stream the first playable audio directly, keep replay persistence off the critical path and compare against passage delivery. Extend to streamed text and transcription after the audio path is reliable. See phase 2 of the plan for timing goals.
4. Iterate on a three-minute sourced story with delivery changes chosen from the listening test. Try isolated script changes before changing the voice. Do not silently roll the lab into users’ daily generation.

## Run the comparison

Xcode 16, iOS 18, SwiftUI, scheme Told. Run Debug with `--listening-lab` or navigate to You → Listening lab in the signed-in app. This launch argument opens the standalone lab without login or network requests. Relaunch without it for normal navigation. Use the SwiftUI previews in [ListeningLab.swift](../ios/Told/Features/ListeningLab.swift) for light and dark. A dedicated GPT iOS Preview control was unavailable here. The verified preview used Apple's iPhone 16 Pro simulator.

From the repo root, with an iPhone 16 Pro simulator booted, use the following commands. Adjust the device name for another runtime. Keep ad hoc signing enabled for simulator Keychain support.

```sh
xcodebuild -project ios/Told.xcodeproj -scheme Told -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -derivedDataPath /tmp/told-lab-build CODE_SIGN_IDENTITY=- build
xcrun simctl install booted /tmp/told-lab-build/Build/Products/Debug-iphonesimulator/Told.app
xcrun simctl launch --terminate-running-process booted com.toldai.preview --listening-lab
```

[Renderer](../backend/scripts/listening-lab.ts) → [manifest and MP3 files](../ios/Told/Resources/ListeningLab/stories.json) → Debug player. Six real renders used ElevenLabs credits. Playback is free and local. The script uses the project's existing config reader and needs valid local environment settings even though only ElevenLabs receives a request. Timing sidecars allow resuming a partial render. The Xcode project and [Ruby generator](../ios/scripts/generate_project.rb) both include the folder in Debug and exclude it from Release.

| Story | A duration | B duration | A render | B render |
| --- | ---: | ---: | ---: | ---: |
| Search indexing | 36.4 s | 33.6 s | 15.3 s | 11.9 s |
| Snowfall | 32.8 s | 30.4 s | 12.1 s | 10.9 s |
| Venus | 41.6 s | 39.4 s | 13.4 s | 13.9 s |

These are single offline asset generation runs. Shorter duration alone says nothing about listener preference. The lab tests delivery only, with one pre-rendered voice and model. Story selection, A/B switching, seeking, pause, transcript and delivery notes work locally. Switching starts the new clip from the beginning. There is no live Ask, preference capture or provider selector in the lab yet. The main player now distinguishes waiting for a continuation from resuming a story in both full and mini views.

## Live app and code map

- Follow [iOS setup](../ios/README.md) and [deployment](backend/DEPLOYMENT.md). Use Node 22, Docker Compose, the TypeScript Fastify API on localhost port 8080 and Supabase. Run `docker compose up -d --build`, check `curl -fsS http://localhost:8080/ready`, then use `docker compose logs -f --tail 200 api`. No backend deployment or schema changes were made in this iteration.
- Local config lives in ignored `backend/.env` and `ios/Config/Local.xcconfig`. Only public connection settings belong on the phone. Debug password login uses the existing confirmed account in ignored `backend/.env.test-account`. Never print or commit credentials. Production email codes still need the sender domain and SMTP setup verified. No Apple or Google login is planned.
- [ConversationModel](../ios/Told/App/AppModel.swift) and [Ask](../ios/Told/Features/Ask.swift) submit a final transcript once after recording ends or at 60 seconds. [LiveBackend](../ios/Told/Services/LiveBackend.swift) posts jobs and polls every 500 ms for progressive answers, two seconds otherwise. [PlaybackController](../ios/Told/Services/PlaybackController.swift) plays local files, checkpoints and inserts deep dives. Preserve pause, cancellation, seeking and replay. A second question cuts the prior dive at the heard position. The approved soft tap and 1.4-second return pause are intentional.
- [Worker](../backend/src/worker.ts) runs one job at a time per process. [Job claiming](../supabase/migrations/20261018112401_initial_backend.sql) uses creation order. Daily cache misses render five stories in sequence. Reserve interactive capacity even when one worker is busy. Keep ownership checks, cancellation, limits and leases. Daily cache version 4 should change when production editorial or delivery behavior changes.
- [Providers](../backend/src/providers.ts) routes context/general answers in one model call. Web and market branches add verification. The worker passes entire transcripts and prior answers, including unheard parts. Add an anchored heard excerpt for ambiguous follow-ups. The selected model variables are OPENAI_ANSWER_MODEL, OPENAI_SCRIPT_MODEL, OPENAI_MODEL and OPENAI_TRANSCRIBE_MODEL. Verify availability before changing them. Prior tests used Luna for answers/writing, Sol for research, Eryn v4 for briefings and v4 Turbo for answers.
- [Editorial](../backend/src/editorial.ts) targets 160–210 words per story and routing targets 30–60 words for ordinary follow-ups. [Delivery](../backend/src/delivery.ts) adds slow tags everywhere. Production passes one tone so the paragraph planner is bypassed. [Passage splitting](../backend/src/progressive.ts) yields up to two files after text validation. The provider collects WebSocket chunks into a buffer. Each part is uploaded and signed before the client downloads it. Keep owner-only access and account deletion for any new persisted audio. App restart currently keeps the available prefix without reconnecting.
- [Timing notes](backend/TIMING-AND-ROUTING.md) and [editorial history](backend/PODCAST-EDITORIAL.md) include older trials. The 7.122 s playback result is historical and excludes recording and transcription. Use client and server logs together. Do not confuse provider first bytes with audible speech.

## Checks and boundaries

The simulator unit suite passed 23 tests. A new UI test switched from A to B while playing, observed the playhead advance and paused successfully. Release built and its bundle excluded the lab folder. The generator passed a separate TypeScript check. Earlier review ran 18 backend tests successfully including a local socket retry. Two integration tests were skipped. This pass did not revalidate hosted login, live news generation, iPhone hardware or the pending streaming design. No subjective listening verdict has been recorded.

```sh
xcodebuild -project ios/Told.xcodeproj -scheme Told -destination 'platform=iOS Simulator,name=iPhone 16 Pro' CODE_SIGN_IDENTITY=- test -only-testing:ToldTests -only-testing:ToldUITests/ToldUITests/testLabSwitchesDuringPlayback
npm --prefix backend run check
npm --prefix backend test
```

For database integration use `bash backend/test/run-local.sh` with local Supabase running. Keep test data isolated from hosted accounts. The landing site is independent and outside this audio iteration. The full roadmap includes daily custom sections, news quality, geography and localization after the listening prototype. English first, no calendar or weather.
