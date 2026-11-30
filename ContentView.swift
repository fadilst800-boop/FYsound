
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct Track: Identifiable {
    let id = UUID()
    let title: String
    let url: URL
}

struct ContentView: View {
    @State private var tracks: [Track] = []
    @State private var player: AVPlayer?
    @State private var currentTrack: Track?
    @State private var isPlaying = false
    @State private var showImporter = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 76))
                    .foregroundStyle(.purple)

                Text("FYsound")
                    .font(.largeTitle.bold())

                Text("Your music, your world.")
                    .foregroundStyle(.secondary)

                Button {
                    showImporter = true
                } label: {
                    Label("Impor Musik", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.purple)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                if let track = currentTrack {
                    VStack(spacing: 12) {
                        Text(track.title)
                            .font(.headline)
                            .lineLimit(1)

                        Button {
                            if isPlaying {
                                player?.pause()
                            } else {
                                player?.play()
                            }
                            isPlaying.toggle()
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 35))
                        }
                    }
                    .padding()
                }

                List {
                    ForEach(tracks) { track in
                        Button {
                            play(track)
                        } label: {
                            Label(track.title, systemImage: "music.note")
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .padding()
            .background(Color.black)
            .foregroundStyle(.white)
            .navigationTitle("Library")
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                importTracks(result)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func importTracks(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }

        for url in urls {
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let destination = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
            )[0].appendingPathComponent(url.lastPathComponent)

            do {
                if !FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.copyItem(
                        at: url,
                        to: destination
                    )
                }

                if !tracks.contains(where: {
                    $0.url.lastPathComponent == destination.lastPathComponent
                }) {
                    tracks.append(
                        Track(
                            title: destination.deletingPathExtension().lastPathComponent,
                            url: destination
                        )
                    )
                }
            } catch {
                print("Import error: \(error)")
            }
        }
    }

    private func play(_ track: Track) {
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                mode: .default
            )
            try AVAudioSession.sharedInstance().setActive(true)

            player = AVPlayer(url: track.url)
            currentTrack = track
            player?.play()
            isPlaying = true
        } catch {
            print("Playback error: \(error)")
        }
    }
}
