# The next told. prototype

Keep SwiftUI, the illustrated identity, Home / Ask / You, the persistent player, the shared timeline and the current account and storage services. Make one three-minute story worth finishing, interrupting and returning to before expanding daily coverage.

## 1. Find the host's rhythm

The first listening lab lives in Debug under You → Listening lab. Launch with `--listening-lab` to skip account restoration and daily generation. The light and dark SwiftUI previews are in [ListeningLab.swift](../ios/Told/Features/ListeningLab.swift). These prepared clips work offline. A release build excludes the lab.

Three short English explainers cover search indexing, snow and sound, and Venus. They are original listening exercises, separate from the news feed. Both takes use Eryn on Eleven v4 and the same transcript. A applies the current calm, slow direction and fixed paragraph pauses. B uses sparse changes of tone and lets punctuation set the pace. Listen before opening the delivery notes. Switch takes to restart at the beginning. Generation time includes ElevenLabs synthesis and decoding, excluding research, upload and playback.

Run this from the repo root with Node 22, backend dependencies and the configured local ElevenLabs credentials to regenerate missing takes. Each new take consumes credits. Cached takes are keyed by text, voice ID and model.

```sh
node --env-file=backend/.env --import ./backend/node_modules/tsx/dist/loader.mjs backend/scripts/listening-lab.ts
```

For another rendering, set LAB_MODEL and, when changing the configured voice ID, LAB_VOICE_LABEL. Rebuild the app after generation. The manifest selects one set at a time. Keep only the selected audio and corresponding timing files when committing.

Next, compare writing separately from performance. Pick a verified fact set, identify the angle, outline the story, write for speech, review for clarity and attribution, then direct each passage. Try a thoughtful single host first, followed by a curious two-host conversation and a short documentary. Vary the opening, change pace when the meaning shifts and leave room for the listener. Prefer one memorable idea over a list. Preserve uncertainty and never invent a hook. Compare voices and models on identical words. Record preference, where attention drifted, what the listener remembers and any pronunciation errors. Promote the winning treatment only after testing a full-length story.

## 2. Make interruptions feel conversational

Keep press-to-ask and typed input. Stream microphone transcription during recording, commit once at Finish & Ask, discard cancelled turns. Evaluate GPT-Live-Transcribe and retain file transcription as a fallback with GPT-Transcribe. Replace the deprecated mini transcription default before its [scheduled retirement](https://developers.openai.com/api/docs/deprecations).

Give interactive requests capacity independent of the daily worker. Send the playback position and heard context so “what did she just mean?” refers to the right sentence. Route stable explanations directly. Search when freshness matters and verify current claims before speaking. Never announce a search before routing confirms one.

Start with Eryn and [Eleven v4 Turbo streaming](https://elevenlabs.io/docs/eleven-api/guides/how-to/websockets/realtime-tdd). Deliver playable audio to iOS as it arrives, with private replay storage in parallel. Keep the existing download path for recovery. Compare the same questions with [OpenAI Realtime](https://developers.openai.com/api/docs/guides/voice-agents), judging continuity of voice, factual fidelity and latency. Consider GPT-Live later if hands-free conversation becomes desirable.

Move the quiet cue to submission. Try a single prerecorded acknowledgement only for slower responses, with a subtle optional pulse. Cancel feedback on pause, interruption, failure or answer arrival. Avoid repeated speech and a second lead-in.

Measure finish-to-first-answer audio on device, excluding acknowledgement sounds from success. The prior 7.1 seconds was one typed context example. Log transcription, queue, routing, lookup, first provider audio, first playback, stalls and completion. Compare median and p95 on repeated matched runs, including while a daily job runs. Initial targets are immediate feedback under 200 ms, direct speech in 1–2.5 seconds and researched speech in 3–8 seconds when evidence permits. Report misses separately.

## 3. Refine the player

Keep the artwork and timeline stable through listening, recording with live text, thinking with accessible feedback, and answering. Distinguish buffering from returning to the story. Insert one segment per question, cut interrupted answers at the heard position and resume at the checkpoint. Verify cancellation, late results, seeking, replay, headphones, backgrounding and reconnects.

## 4. Test away from the screen

Listen on a walk and during a commute. Check whether a listener can explain the story, ask twice without losing their place and tell when the host is working. Compare quiet and noisy environments, accents, speakers and headphones. Test VoiceOver, large type, dark mode and transition sounds off.

## 5. Expand daily coverage

After the listening test, add user-defined sections, overnight preparation, shared interest caches, local relevance, deduplication and source quality checks. Keep source rights, timestamps and attribution visible. Continue with English first. Leave calendar and weather out.
