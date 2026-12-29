import Foundation
import AVFoundation
import Observation
import OSLog

@MainActor @Observable final class PlaybackController: NSObject, AVAudioPlayerDelegate {
    private(set) var briefing: Briefing?
    private(set) var index = 0
    private(set) var position: Double = 0
    private(set) var duration: Double = 1
    private(set) var isPlaying = false
    private(set) var isAnswer = false
    private(set) var deepDives: [DeepDive] = []
    private(set) var activeAnswer: ResearchAnswer?
    private(set) var isTransitioning = false
    private var transitionTask: Task<Void, Never>?
    private var transitionID = UUID()
    private var selectedSegmentID: String?
    var error: String?
    var speed: Float = 1 { didSet { player?.rate = speed; persist() } }
    var transitionSoundsEnabled = true { didSet { store.save(transitionSoundsEnabled, key: "transitionSounds"); if !transitionSoundsEnabled { cuePlayer?.stop() } } }
    private var answerRequestedAt: Date?
    private var audioPartIndex = 0
    private(set) var waitingForAudio = false
    private var audioOffset: Double { guard let parts = activeAnswer?.audioParts else { return 0 }; return parts.prefix(audioPartIndex).reduce(0) { $0 + $1.duration } }
    private var cuePlayer: AVAudioPlayer?
    private var player: AVAudioPlayer?
    private let audioResolver: (String) -> URL?
    private var ticker: Timer?
    private let store: LocalStore
    private var checkpointPosition: Double?
    var story: Story? { guard let briefing, briefing.stories.indices.contains(index) else { return nil }; return briefing.stories[index] }
    var segments: [ListeningSegment] {
        guard let briefing else { return [] }
        var result: [ListeningSegment] = []
        for (i, story) in briefing.stories.enumerated() {
            var cursor = 0.0
            let dives = deepDives.enumerated().filter { $0.element.storyID == story.id }.sorted {
                $0.element.storyPosition == $1.element.storyPosition ? $0.offset < $1.offset : $0.element.storyPosition < $1.element.storyPosition
            }
            for (_, dive) in dives {
                let insertion = min(story.duration, max(cursor, dive.storyPosition))
                if insertion > cursor { result.append(ListeningSegment(id: "\(story.id)-\(cursor)", storyIndex: i, start: cursor, end: insertion, answer: nil)) }
                let length = dive.interrupted ? dive.heard : dive.audioDuration
                if length > 0 { result.append(ListeningSegment(id: dive.id, storyIndex: i, start: 0, end: length, answer: dive.answer)) }
                cursor = insertion
            }
            if cursor < story.duration { result.append(ListeningSegment(id: "\(story.id)-\(cursor)", storyIndex: i, start: cursor, end: story.duration, answer: nil)) }
        }
        return result
    }
    var currentSegmentID: String? {
        if let activeAnswer { return activeAnswer.id }
        if let selectedSegmentID, segments.contains(where: { $0.id == selectedSegmentID }) { return selectedSegmentID }
        return segments.last { $0.storyIndex == index && $0.answer == nil && position >= $0.start - 0.01 }?.id
    }
    var sessionDuration: Double { segments.reduce(0) { $0 + $1.duration } }
    var sessionPosition: Double {
        var elapsed = 0.0
        for segment in segments {
            if segment.id == currentSegmentID { return elapsed + min(segment.duration, max(0, position - segment.start)) }
            elapsed += segment.duration
        }
        return elapsed
    }
    func seekSession(_ value: Double) {
        let wasPlaying = isPlaying || isTransitioning
        cancelTransition()
        var remaining = min(max(0, value), sessionDuration)
        for (i, segment) in segments.enumerated() {
            if remaining < segment.duration || i == segments.count - 1 {
                activate(segment, offset: remaining, resume: wasPlaying)
                return
            }
            remaining -= segment.duration
        }
    }
    private func activate(_ segment: ListeningSegment, offset: Double = 0, resume: Bool, cue: ListeningCue? = nil) {
        guard let briefing else { return }
        cancelTransition()
        index = segment.storyIndex; selectedSegmentID = segment.id
        activeAnswer = segment.answer; isAnswer = segment.answer != nil
        checkpointPosition = segment.answer.flatMap { answer in deepDives.first { $0.id == answer.id }?.storyPosition }
        if let answer = segment.answer { loadAnswerAudio(answer) } else { loadAudio(briefing.stories[index].audioResource) }
        seek(segment.start + min(offset, segment.duration))
        if resume && offset < segment.duration - 0.01 { if let cue { playWithCue(cue) } else { play() } }
    }
    private func cancelTransition() {
        waitingForAudio = false
        cuePlayer?.stop(); cuePlayer = nil
        transitionTask?.cancel(); transitionTask = nil; transitionID = UUID(); isTransitioning = false
    }
    init(store: LocalStore, audioResolver: ((String) -> URL?)? = nil) {
        self.audioResolver = audioResolver ?? { AudioCache.url($0) }
        self.store = store
        super.init()
        transitionSoundsEnabled = store.load("transitionSounds") ?? true
        if let saved: PlaybackCheckpoint = store.load("playback"), saved.briefing.stories.indices.contains(saved.index) {
            briefing = saved.briefing; index = saved.index; speed = saved.speed
            deepDives = (saved.deepDives ?? []).map { dive in
                var restored = dive
                if restored.answer.audioComplete == false { restored.answer.audioComplete = true }
                return restored
            }
            if let answer = deepDives.first(where: { $0.id == saved.activeAnswerID })?.answer {
                activeAnswer = answer; isAnswer = true; checkpointPosition = saved.position
                loadAnswerAudio(answer); seek(saved.answerPosition ?? 0)
            } else { loadAudio(saved.briefing.stories[index].audioResource); seek(saved.position) }
        }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            Task { @MainActor in
                guard let player = self.player, !self.waitingForAudio else { return }
                self.position = self.audioOffset + player.currentTime
                self.isPlaying = player.isPlaying
                self.persist()
                if self.isPlaying, let segment = self.segments.first(where: { $0.id == self.currentSegmentID }), self.position >= segment.end - 0.04 {
                    self.finishCurrentSegment()
                }
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged(_:)), name: AVAudioSession.routeChangeNotification, object: nil)
    }
    @objc private func interrupted() { pause() }
    @objc private func routeChanged(_ note: Notification) {
        if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { pause() }
    }
    private func loadAudio(_ resource: String) {
        player?.stop(); player = nil; audioPartIndex = 0; isPlaying = false; error = nil
        guard let url = audioResolver(resource) else { error = "This audio isn’t downloaded. Pull down to refresh Home, then open the story again."; player = nil; return }
        do {
            let audio = try AVAudioPlayer(contentsOf: url)
            audio.enableRate = true; audio.rate = speed; audio.delegate = self; audio.prepareToPlay()
            player = audio; duration = audio.duration; position = 0
        } catch { self.error = "Audio couldn’t open. Try playing the story again." }
    }
    func start(_ briefing: Briefing, at index: Int = 0) {
        guard briefing.stories.indices.contains(index) else { return }
        if self.briefing?.id == briefing.id, self.story?.id == briefing.stories[index].id, !isAnswer, player != nil { if !isTransitioning { play() }; return }
        cancelTransition(); selectedSegmentID = nil
        deepDives = []; activeAnswer = nil
        self.briefing = briefing; self.index = index; checkpointPosition = nil; isAnswer = false
        loadAudio(briefing.stories[index].audioResource); playWithCue(.story); persist()
    }
    private func playWithCue(_ cue: ListeningCue) {
        cancelTransition()
        guard player != nil else { return }
        player?.pause(); isPlaying = false
        isTransitioning = true
        let token = UUID(); transitionID = token
        var leadIn = 0.3
        if transitionSoundsEnabled {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                let sound = try AVAudioPlayer(data: cue.waveData)
                sound.volume = 1; // Cue samples are already mastered at the quiet preview level.
                sound.prepareToPlay()
                if sound.play() { cuePlayer = sound; leadIn += sound.duration }
            } catch { /* An optional cue must never prevent narration. */ }
        }
        transitionTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(leadIn)) } catch { return }
            guard let self, self.transitionID == token else { return }
            self.play()
        }
    }
    func play() {
        cancelTransition()
        guard let player else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            if player.currentTime >= player.duration - 0.1 {
                if isAnswer { finishCurrentSegment(); return }
                player.currentTime = 0
            }
            player.play(); isPlaying = player.isPlaying
            if isPlaying, isAnswer, let started = answerRequestedAt {
                Logger(subsystem: "com.toldai.preview", category: "Timing").info("stage=client_answer_playing durationMs=\(Int(Date().timeIntervalSince(started) * 1000))")
                answerRequestedAt = nil
            }
        } catch { self.error = "Audio is unavailable. Try again." }
    }
    func pause() { waitingForAudio = false; cancelTransition(); player?.pause(); isPlaying = false; persist() }
    func toggle() { (isPlaying || isTransitioning) ? pause() : play() }
    func seek(_ value: Double) {
        let clamped = min(max(0, value), duration)
        if let answer = activeAnswer, let parts = answer.audioParts, !parts.isEmpty {
            var offset = 0.0
            for (i, part) in parts.enumerated() {
                if clamped < offset + part.duration || i == parts.count - 1 {
                    if audioPartIndex != i {
                        let resume = isPlaying
                        loadAnswerAudio(answer, part: i)
                        player?.currentTime = clamped - offset
                        if resume { play() }
                    } else { player?.currentTime = clamped - offset }
                    break
                }
                offset += part.duration
            }
        } else { player?.currentTime = clamped }
        position = clamped; persist()
    }
    private func loadAnswerAudio(_ answer: ResearchAnswer, part: Int = 0) {
        guard let parts = answer.audioParts, !parts.isEmpty else { loadAudio(answer.audioResource); return }
        guard parts.indices.contains(part) else { return }
        loadAudio(parts[part].audioResource)
        audioPartIndex = part
        duration = parts.reduce(0) { $0 + $1.duration }
        position = audioOffset
    }
    func updateAnswer(_ answer: ResearchAnswer) {
        guard let i = deepDives.firstIndex(where: { $0.id == answer.id }) else { return }
        deepDives[i].answer = answer
        if let parts = answer.audioParts { deepDives[i].audioDuration = parts.reduce(0) { $0 + $1.duration } }
        guard activeAnswer?.id == answer.id else { persist(); return }
        activeAnswer = answer; duration = deepDives[i].audioDuration
        if waitingForAudio {
            waitingForAudio = false; cancelTransition()
            if let parts = answer.audioParts, parts.indices.contains(audioPartIndex + 1) {
                loadAnswerAudio(answer, part: audioPartIndex + 1); play()
            } else { finishCurrentSegment() }
        }
        persist()
    }
    func failPendingAnswer() {
        guard var answer = activeAnswer, answer.audioComplete == false else { return }
        answer.audioComplete = true
        pause(); updateAnswer(answer)
        error = "The rest of this answer could not load. You can ask again or continue the story."
    }
    func skip(_ delta: Int) {
        guard let briefing else { return }
        let target = index + delta
        guard briefing.stories.indices.contains(target) else { return }
        cancelTransition(); selectedSegmentID = nil
        finishDive(interrupted: true)
        checkpointPosition = nil; isAnswer = false; activeAnswer = nil; index = target
        loadAudio(briefing.stories[index].audioResource); playWithCue(.story); persist()
    }
    func beginQuestion() {
        cancelTransition(); selectedSegmentID = nil
        if checkpointPosition == nil { checkpointPosition = position }
        pause()
        finishDive(interrupted: true)
    }
    func playAnswer(_ answer: ResearchAnswer, requestedAt: Date? = nil) {
        answerRequestedAt = requestedAt
        deepDives.append(DeepDive(id: answer.id, storyID: story?.id ?? "", storyPosition: checkpointPosition ?? position, answer: answer, parentDiveID: activeAnswer?.id, parentPosition: isAnswer ? position : nil))
        cancelTransition(); selectedSegmentID = nil
        activeAnswer = answer; isAnswer = true; loadAnswerAudio(answer)
        deepDives[deepDives.count - 1].audioDuration = duration
        playWithCue(.answer)
    }
    func restoreStory(resume: Bool) {
        guard let story, let checkpointPosition else { return }
        cancelTransition(); selectedSegmentID = nil
        finishDive(interrupted: true)
        activeAnswer = nil; isAnswer = false; loadAudio(story.audioResource); seek(checkpointPosition)
        self.checkpointPosition = nil
        if resume {
            if checkpointPosition >= duration - 0.1 { finishCurrentSegment() }
            else { play() }
        }
    }
    private func finishDive(interrupted: Bool) {
        guard isAnswer, let id = activeAnswer?.id, let i = deepDives.firstIndex(where: { $0.id == id }) else { return }
        deepDives[i].heard = position
        deepDives[i].interrupted = interrupted && (activeAnswer?.audioComplete == false || position < deepDives[i].audioDuration - 0.1)
    }
    func finishCurrentSegment() {
        guard !isTransitioning else { return }
        if let answer = activeAnswer, let parts = answer.audioParts, !deepDives.contains(where: { $0.id == answer.id && $0.interrupted }) {
            if parts.indices.contains(audioPartIndex + 1) {
                loadAnswerAudio(answer, part: audioPartIndex + 1); play(); return
            }
            if answer.audioComplete == false {
                player?.pause(); position = duration; isPlaying = false
                waitingForAudio = true; isTransitioning = true; persist(); return
            }
        }
        let timeline = segments
        guard let current = timeline.firstIndex(where: { $0.id == currentSegmentID }) else { return }
        player?.pause(); isPlaying = false
        position = timeline[current].end
        player?.currentTime = position - audioOffset
        if isAnswer { finishDive(interrupted: deepDives.first { $0.id == activeAnswer?.id }?.interrupted ?? false) }
        guard timeline.indices.contains(current + 1) else { persist(); return }
        let next = timeline[current + 1]
        let nextCue: ListeningCue? = next.answer != nil ? .answer : (next.storyIndex != index ? .story : nil)
        if (isAnswer && next.answer == nil) || next.storyIndex != index {
            isTransitioning = true
            let token = UUID(); transitionID = token
            let pauseMilliseconds = next.storyIndex != index ? 1000 : 1400
            transitionTask = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(pauseMilliseconds)) } catch { return }
                guard let self, self.transitionID == token else { return }
                self.activate(next, resume: true, cue: nextCue)
            }
        } else { activate(next, resume: true, cue: nextCue) }
    }
    func clear() { cancelTransition(); selectedSegmentID = nil; deepDives = []; activeAnswer = nil; player?.stop(); player = nil; briefing = nil; index = 0; position = 0; isPlaying = false; isAnswer = false; checkpointPosition = nil }
    private func persist() {
        guard let briefing else { return }
        store.save(PlaybackCheckpoint(briefing: briefing, index: index, position: checkpointPosition ?? position, speed: speed, deepDives: deepDives, activeAnswerID: activeAnswer?.id, answerPosition: isAnswer ? position : nil), key: "playback")
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard player === self.player else { return }
            self.isPlaying = false
            if flag { self.finishCurrentSegment() } else { self.error = "Playback stopped. Try again." }
        }
    }
}


/// Original, locally synthesized quiet soft-tap cues: no network or licensed samples.
enum ListeningCue {
    case story, answer
    var waveData: Data {
        let rate = 44100
        let length = self == .story ? 0.65 : 0.38
        let count = Int(Double(rate) * length)
        var pcm = Data(capacity: count * 2)
        // Same low, gently descending felt tap as the approved preview.
        // Story cues retain a silent tail to preserve the existing lead-in timing.
        let tapLength = 0.38
        for i in 0..<count {
            let time = Double(i) / Double(rate)
            let phase = 2 * Double.pi * (240 * time + 65 * 0.045 * (1 - exp(-time / 0.045)))
            let release = max(0, min(1, (tapLength - time) / 0.08))
            let envelope = pow(1 - exp(-time / 0.022), 2) * exp(-time / 0.065) * release
            let sample = 0.12 * envelope * (sin(phase) + 0.10 * sin(phase * 1.5))
            var value = Int16(max(-1, min(1, sample)) * 32767).littleEndian
            withUnsafeBytes(of: &value) { pcm.append(contentsOf: $0) }
        }
        var data = Data()
        func label(_ text: String) { data.append(contentsOf: text.utf8) }
        func number<T: FixedWidthInteger>(_ value: T) { var value = value.littleEndian; withUnsafeBytes(of: &value) { data.append(contentsOf: $0) } }
        label("RIFF"); number(UInt32(36 + pcm.count)); label("WAVEfmt ")
        number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(rate))
        number(UInt32(rate * 2)); number(UInt16(2)); number(UInt16(16)); label("data"); number(UInt32(pcm.count)); data.append(pcm)
        return data
    }
}
