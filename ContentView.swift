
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

struct MusicPlaylist: Identifiable, Codable {
    var id = UUID()
    var name: String
    var trackFileNames: [String]
}

struct ContentView: View {
    @State private var tracks: [Track] = []
    @State private var playlists: [MusicPlaylist] = []
    @State private var favorites: Set<String> = []
    @State private var player: AVPlayer?
    @State private var currentTrack: Track?
    @State private var isPlaying = false
    @State private var showImporter = false
    @State private var showCreatePlaylist = false
    @State private var newPlaylistName = ""
    @State private var selectedTrack: Track?
    @State private var showPlaylistChooser = false
    @State private var expandedPlaylistID: UUID?

    private let tracksKey = "FYsound.savedTracks"
    private let favoritesKey = "FYsound.favoriteTracks"
    private let playlistsKey = "FYsound.playlists"

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 60))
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
                    VStack(spacing: 12) {
                        Text(track.title)
                            .font(.headline)
                            .lineLimit(1)

                        HStack(spacing: 35) {
                            Button {
                                toggleFavorite(track)
                            } label: {
                                Image(systemName: favorites.contains(track.fileName) ? "heart.fill" : "heart")
                                    .foregroundStyle(.pink)
                            }

                            Button {
                                togglePlayback()
                            } label: {
                                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title)
                            }
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                }

                List {
                    Section {
                        Button {
                            showCreatePlaylist = true
                        } label: {
                            Label("Buat Playlist Baru", systemImage: "plus.square")
                                .foregroundStyle(.purple)
                        }

                        ForEach(playlists) { playlist in
                            VStack(alignment: .leading, spacing: 10) {
                                Button {
                                    withAnimation {
                                        expandedPlaylistID =
                                            expandedPlaylistID == playlist.id
                                            ? nil : playlist.id
                                    }
                                } label: {
                                    HStack {
                                        Image(systemName: "music.note.list")
                                            .foregroundStyle(.purple)

                                        VStack(alignment: .leading) {
                                            Text(playlist.name)
                                                .foregroundStyle(.white)
                                            Text("\(playlist.trackFileNames.count) lagu")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }

                                        Spacer()

                                        Image(systemName:
                                            expandedPlaylistID == playlist.id
                                            ? "chevron.up" : "chevron.down"
                                        )
                                        .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)

                                if expandedPlaylistID == playlist.id {
                                    ForEach(playlist.trackFileNames, id: \.self) { fileName in
                                        if let track = tracks.first(where: {
                                            $0.fileName == fileName
                                        }) {
                                            HStack {
                                                Button {
                                                    play(track)
                                                } label: {
                                                    Label(track.title, systemImage: "play.circle")
                                                        .foregroundStyle(.white)
                                                }

                                                Spacer()

                                                Button {
                                                    removeFromPlaylist(track, playlist)
                                                } label: {
                                                    Image(systemName: "minus.circle")
                                                        .foregroundStyle(.red)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 5)
                        }
                        .onDelete(perform: deletePlaylists)
                    } header: {
                        Text("Playlist Saya")
                    }

                    Section("Semua Lagu") {
                        if tracks.isEmpty {
                            Text("Impor musik dari aplikasi File.")
                                .foregroundStyle(.secondary)
                        }

                        ForEach(tracks) { track in
                            trackRow(track)
                        }
                    }

                    Section("Favorit") {
                        ForEach(tracks.filter {
                            favorites.contains($0.fileName)
                        }) { track in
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
            .alert("Buat Playlist", isPresented: $showCreatePlaylist) {
                TextField("Nama playlist", text: $newPlaylistName)

                Button("Buat") {
                    createPlaylist()
                }

                Button("Batal", role: .cancel) {
                    newPlaylistName = ""
                }
            } message: {
                Text("Masukkan nama playlist baru.")
            }
            .confirmationDialog(
                "Tambahkan lagu ke playlist",
                isPresented: $showPlaylistChooser,
                titleVisibility: .visible
            ) {
                ForEach(playlists) { playlist in
                    Button(playlist.name) {
                        if let track = selectedTrack {
                            addToPlaylist(track, playlist)
                        }
                    }
                }
                Button("Batal", role: .cancel) {}
            }
            .onAppear {
                loadData()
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
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)

            Spacer()

            Menu {
                Button {
                    toggleFavorite(track)
                } label: {
                    Label("Favorit", systemImage: "heart")
                }

                Button {
                    selectedTrack = track
                    showPlaylistChooser = true
                } label: {
                    Label("Tambah ke Playlist", systemImage: "plus")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.white)
                    .padding(8)
            }
        }
    }

    private func loadData() {
        let defaults = UserDefaults.standard

        tracks = defaults.stringArray(forKey: tracksKey)?.compactMap {
            name in
            let url = FileManager.default.urls(
                for: .documentDirectory,
                in: .userDomainMask
            )[0].appendingPathComponent(name)

            guard FileManager.default.fileExists(atPath: url.path) else {
                return nil
            }

            return Track(
                title: url.deletingPathExtension().lastPathComponent,
                fileName: name
            )
        } ?? []

        favorites = Set(
            defaults.stringArray(forKey: favoritesKey) ?? []
        )

        if let data = defaults.data(forKey: playlistsKey),
           let saved = try? JSONDecoder().decode(
                [MusicPlaylist].self,
                from: data
           ) {
            playlists = saved
        }
    }

    private func saveTracks() {
        UserDefaults.standard.set(
            tracks.map(\.fileName),
            forKey: tracksKey
        )
    }

    private func saveFavorites() {
        UserDefaults.standard.set(
            Array(favorites),
            forKey: favoritesKey
        )
    }

    private func savePlaylists() {
        if let data = try? JSONEncoder().encode(playlists) {
            UserDefaults.standard.set(data, forKey: playlistsKey)
        }
    }

    private func createPlaylist() {
        let name = newPlaylistName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !name.isEmpty else { return }

        playlists.append(
            MusicPlaylist(name: name, trackFileNames: [])
        )

        newPlaylistName = ""
        savePlaylists()
    }

    private func deletePlaylists(at offsets: IndexSet) {
        playlists.remove(atOffsets: offsets)
        savePlaylists()
    }

    private func addToPlaylist(
        _ track: Track,
        _ playlist: MusicPlaylist
    ) {
        guard let index = playlists.firstIndex(where: {
            $0.id == playlist.id
        }) else { return }

        if !playlists[index].trackFileNames.contains(track.fileName) {
            playlists[index].trackFileNames.append(track.fileName)
            savePlaylists()
        }
    }

    private func removeFromPlaylist(
        _ track: Track,
        _ playlist: MusicPlaylist
    ) {
        guard let index = playlists.firstIndex(where: {
            $0.id == playlist.id
        }) else { return }

        playlists[index].trackFileNames.removeAll {
            $0 == track.fileName
        }

        savePlaylists()
    }

    private func toggleFavorite(_ track: Track) {
        if favorites.contains(track.fileName) {
            favorites.remove(track.fileName)
        } else {
            favorites.insert(track.fileName)
        }

        saveFavorites()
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

    private func configureAudio() throws {
        try AVAudioSession.sharedInstance().setCategory(
            .playback,
            mode: .default
        )
        try AVAudioSession.sharedInstance().setActive(true)

        let commands = MPRemoteCommandCenter.shared()

        commands.playCommand.addTarget { _ in
            player?.play()
            isPlaying = true
            updateNowPlaying()
            return .success
        }

        commands.pauseCommand.addTarget { _ in
            player?.pause()
            isPlaying = false
            updateNowPlaying()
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

        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: "FYsound",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
    }

    private func play(_ track: Track) {
        do {
            try configureAudio()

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
