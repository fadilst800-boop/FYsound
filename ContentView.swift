
import SwiftUI
import AVFoundation
import MediaPlayer
import UniformTypeIdentifiers

struct Track: Identifiable, Codable, Equatable {
    let title: String
    let fileName: String

    var id: String { fileName }

    var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }
}

struct ContentView: View {
    @State private var tracks: [Track] = []
    @State private var favoriteFileNames: Set<String> = []
    @State private var player: AVPlayer?
    @State private var currentTrack: Track?
    @State private var isPlaying = false
    @State private var showImporter = false
    @State private var remoteCommandsConfigured = false

    private let tracksKey = "FYsound.savedTracks"
    private let favoritesKey = "FYsound.favoriteTracks"

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.purple)

                Text("FYsound")
                    .font(.largeTitle.bold())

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
                    VStack(spacing: 10) {
                        Text(track.title)
                            .font(.headline)
                            .lineLimit(1)

                        HStack(spacing: 32) {
                            Button {
                                toggleFavorite(track)
                            } label: {
                                Image(systemName: favoriteFileNames.contains(track.fileName) ? "heart.fill" : "heart")
                                    .foregroundStyle(.pink)
                                    .font(.title2)
                            }

                            Button {
                                togglePlayback()
                            } label: {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 32))
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                List {
                    Section("Semua Lagu") {
                        if tracks.isEmpty {
                            Text("Belum ada lagu. Impor musik dari File.")
                                .foregroundStyle(.secondary)
                        }

                        ForEach(tracks) { track in
                            trackRow(track)
                        }
                    }

                    Section("Favorit") {
                        let favorites = tracks.filter {
                            favoriteFileNames.contains($0.fileName)
                        }

                        if favorites.isEmpty {
                            Text("Lagu favorit akan muncul di sini.")
                                .foregroundStyle(.secondary)
                        }

                        ForEach(favorites) { track in
                            trackRow(track)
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
            .onAppear {
                loadSavedTracks()
                configureRemoteCommands()
            }
        }
        .preferredColorScheme(.dark)
    }

    private func trackRow(_ track: Track) -> some View {
        HStack {
            Button {
                play(track)
            } label: {
                Label(track.title, systemImage: "music.note")
                    .lineLimit(1)
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                toggleFavorite(track)
            } label: {
                Image(systemName: favoriteFileNames.contains(track.fileName) ? "heart.fill" : "heart")
                    .foregroundStyle(.pink)
            }
            .buttonStyle(.plain)
        }
    }

    private func loadSavedTracks() {
        let names = UserDefaults.standard.stringArray(forKey: tracksKey) ?? []
        let folder = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]

        tracks = names.compactMap { name in
            let url = folder.appendingPathComponent(name)

            guard FileManager.default.fileExists(atPath: url.path) else {
                return nil
            }

            return Track(
                title: url.deletingPathExtension().lastPathComponent,
                fileName: name
            )
        }

        favoriteFileNames = Set(
            UserDefaults.standard.stringArray(forKey: favoritesKey) ?? []
        )
    }

    private func saveTracks() {
        UserDefaults.standard.set(
            tracks.map(\.fileName),
            forKey: tracksKey
        )
    }

    private func saveFavorites() {
        UserDefaults.standard.set(
            Array(favoriteFileNames),
            forKey: favoritesKey
        )
    }

    private func toggleFavorite(_ track: Track) {
        if favoriteFileNames.contains(track.fileName) {
            favoriteFileNames.remove(track.fileName)
        } else {
            favoriteFileNames.insert(track.fileName)
        }

        saveFavorites()
    }

    private func configureRemoteCommands() {
        guard !remoteCommandsConfigured else { return }
        remoteCommandsConfigured = true

        let commands = MPRemoteCommandCenter.shared()

        commands.playCommand.addTarget { _ in
            self.player?.play()
            self.isPlaying = true
            self.updateNowPlaying()
            return .success
        }

        commands.pauseCommand.addTarget { _ in
            self.player?.pause()
            self.isPlaying = false
            self.updateNowPlaying()
            return .success
        }

        commands.togglePlayPauseCommand.addTarget { _ in
            self.togglePlayback()
            return .success
        }
    }

    private func togglePlayback() {
        if isPlaying {
            player?.pause()
            isPlaying = false
        } else {
            player?.play()
            isPlaying = true
        }

        updateNowPlaying()
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else { return }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: "FYsound",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]

        if let currentTime = player?.currentTime().seconds,
           currentTime.isFinite {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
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
                    $0.fileName == destination.lastPathComponent
                }) {
                    tracks.append(
                        Track(
                            title: destination.deletingPathExtension().lastPathComponent,
                            fileName: destination.lastPathComponent
                        )
                    )
                }
            } catch {
                print("Import error: \(error)")
            }
        }

        saveTracks()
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
            updateNowPlaying()
        } catch {
            print("Playback error: \(error)")
        }
    }
}
