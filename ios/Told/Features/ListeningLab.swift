#if DEBUG
import SwiftUI
import AVFoundation

private struct LabStory: Decodable {
    struct Clip: Decodable {
        let file: String
        let seconds: Double
        let duration: Double
    }
    let title, art, transcript, model, voice: String
    let clips: [Clip]

    static func load() -> [LabStory] {
        guard let url = Bundle.main.url(forResource: "stories", withExtension: "json", subdirectory: "ListeningLab"),
              let data = try? Data(contentsOf: url),
              let stories = try? JSONDecoder().decode([LabStory].self, from: data) else { return [] }
        return stories.filter { $0.clips.count == 2 && $0.clips.allSatisfy { $0.duration > 0 } }
    }
}

struct ListeningLab: View {
    private let stories = LabStory.load()
    @State private var index = 0
    @State private var take = 0
    @State private var player: AVAudioPlayer?
    @State private var position = 0.0
    @State private var playing = false
    @State private var failed = false
    @Environment(\.scenePhase) private var scene

    var body: some View {
        Group {
            if stories.isEmpty {
                ContentUnavailableView("No recordings available", systemImage: "headphones")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        comparison(stories[index])
                    }.padding(24)
                }
            }
        }
        .background(Theme.canvas).foregroundStyle(Theme.ink).tint(Theme.ink)
        .navigationTitle("Listening lab").navigationBarTitleDisplayMode(.inline)
        .onDisappear { pause() }
        .onChange(of: scene) { _, phase in if phase != .active { pause() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { _ in pause() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
            if note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { pause() }
        }
        .task(id: playing) {
            while playing && !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                guard let player, playing else { return }
                position = player.currentTime
                if !player.isPlaying { playing = false; position = 0; player.currentTime = 0 }
            }
        }
    }

    @ViewBuilder private func comparison(_ story: LabStory) -> some View {
        let clip = story.clips[take]
        HStack {
            Wordmark(width: 76)
            Spacer()
            Menu {
                ForEach(stories.indices, id: \.self) { i in
                    Button(stories[i].title) { select(i, 0) }
                }
            } label: {
                Label("Story \(index + 1) of \(stories.count)", systemImage: "chevron.down")
                    .labelStyle(.titleAndIcon).font(.subheadline.weight(.medium)).frame(minHeight: 44)
            }
        }
        GeometryReader { geo in
            Artwork(name: story.art).frame(width: geo.size.width, height: geo.size.height).clipped()
        }.frame(height: 182).clipShape(RoundedRectangle(cornerRadius: 28))
        Text(story.title).font(.largeTitle.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        Picker("Recording", selection: Binding(get: { take }, set: { select(index, $0) })) {
            Text("Take A").tag(0)
            Text("Take B").tag(1)
        }.pickerStyle(.segmented)
        VStack(spacing: 4) {
            Slider(value: Binding(get: { position }, set: { seek($0) }), in: 0...clip.duration)
                .accessibilityLabel("Recording position")
            HStack { Text(clock(position)); Spacer(); Text(clock(clip.duration)) }
                .font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary)
        }
        HStack(spacing: 34) {
            Button { seek(max(0, position - 10)) } label: { Image(systemName: "gobackward.10").frame(width: 44, height: 44) }
                .accessibilityLabel("Back ten seconds")
            Button { if playing { pause() } else { play() } } label: {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .foregroundStyle(Theme.canvas).frame(width: 68, height: 68).background(Theme.ink, in: Circle())
            }.accessibilityLabel(playing ? "Pause" : "Play")
            Button { seek(min(clip.duration, position + 10)) } label: { Image(systemName: "goforward.10").frame(width: 44, height: 44) }
                .accessibilityLabel("Forward ten seconds")
        }.font(.title2).frame(maxWidth: .infinity)
        if failed { Text("Couldn’t play this recording. Try another take.").foregroundStyle(.secondary) }
        Text("Switch takes to hear the same words from the beginning.").font(.subheadline).foregroundStyle(Theme.secondary)
        Divider()
        DisclosureGroup("Delivery notes") {
            VStack(alignment: .leading, spacing: 10) {
                Text(take == 0 ? "Calm and slow throughout, with a pause after each paragraph." : "Natural pace, with occasional changes of tone.")
                Text("\(story.voice) · \(story.model) · Generated in \(clip.seconds, specifier: "%.1f") s")
                    .font(.footnote).foregroundStyle(Theme.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
        }
        DisclosureGroup("Transcript") { Text(story.transcript).padding(.top, 12) }
    }

    private func clock(_ time: Double) -> String { String(format: "%d:%02d", Int(time) / 60, Int(time) % 60) }
    private func pause() { player?.pause(); playing = false }
    private func seek(_ seconds: Double) { position = seconds; player?.currentTime = seconds }
    private func select(_ newIndex: Int, _ newTake: Int) {
        let resume = playing
        pause(); player = nil; position = 0; failed = false
        index = newIndex; take = newTake
        if resume { play() }
    }
    private func play() {
        let clip = stories[index].clips[take]
        guard let url = Bundle.main.url(forResource: clip.file, withExtension: nil, subdirectory: "ListeningLab") else { failed = true; return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
            if player == nil { player = try AVAudioPlayer(contentsOf: url) }
            if position >= clip.duration - 0.05 { position = 0 }
            player?.currentTime = position
            playing = player?.play() == true
            failed = !playing
        } catch { failed = true }
    }
}

#Preview("Listening lab") { NavigationStack { ListeningLab() } }
#Preview("Evening") { NavigationStack { ListeningLab() }.preferredColorScheme(.dark) }
#endif
