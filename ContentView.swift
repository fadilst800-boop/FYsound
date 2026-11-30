
import SwiftUI
import AVFoundation
import MediaPlayer
import UniformTypeIdentifiers

struct Track: Identifiable, Codable, Equatable {
    let title: String
    let fileName: String
    let streamURL: URL?

    init(title: String, fileName: String, streamURL: URL? = nil) {
        self.title = title
        self.fileName = fileName
        self.streamURL = streamURL
    }

    var id: String { fileName }

    var url: URL {
        streamURL ?? FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0].appendingPathComponent(fileName)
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

    @State private var shuffle = false
    // 0 = off, 1 = repeat one, 2 = repeat all
    @State private var repeatMode = 0

    @State private var showImporter = false
    @State private var showCreatePlaylist = false
    @State private var showPlaylistChooser = false
    @State private var newPlaylistName = ""
    @State private var selectedTrack: Track?
    @State private var expandedPlaylistID: UUID?

    @State private var isSeeking = false
    @State private var seekValue = 0.0
    @State private var remoteCommandsConfigured = false

    private let tracksKey = "FYsound.savedTracks"
    private let favoritesKey = "FYsound.favoriteTracks"
    private let playlistsKey = "FYsound.playlists"
    private let tracksDataKey = "FYsound.savedTracks.v2"

    private var duration: Double {
        guard let value = player?.currentItem?.duration.seconds,
              value.isFinite, value > 0 else {
            return 1
        }
        return value
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("FYsound")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)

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
                    playerPanel(track)
                }

                List {
                    Section("Cari Musik Online Gratis") {
    OnlineMusicSearchView { title, streamURL in
        let onlineTrack = Track(
            title: title,
            fileName: "online-\(UUID().uuidString)",
            streamURL: streamURL
        )
        tracks.insert(onlineTrack, at: 0)
        play(onlineTrack)
    }

                    }
                    Section("Playlist Saya") {
                        Button {
                            showCreatePlaylist = true
                        } label: {
                            Label(
                                "Buat Playlist Baru",
                                systemImage: "plus.square"
                            )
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

                                        Text(playlist.name)

                                        Spacer()

                                        Text(
                                            "\(playlist.trackFileNames.count) lagu"
                                        )
                                        .foregroundStyle(.secondary)
                                    }
                                }

                                if expandedPlaylistID == playlist.id {
                                    ForEach(
                                        playlist.trackFileNames,
                                        id: \.self
                                    ) { name in
                                        if let track = tracks.first(where: {
                                            $0.fileName == name
                                        }) {
                                            HStack {
                                                Button {
                                                    play(track)
                                                } label: {
                                                    Text(track.title)
                                                }

                                                Spacer()

                                                Button {
                                                    removeFromPlaylist(
                                                        track,
                                                        playlist
                                                    )
                                                } label: {
                                                    Image(
                                                        systemName: "minus.circle"
                                                    )
                                                    .foregroundStyle(.red)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .onDelete(perform: deletePlaylists)
                    }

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
            .navigationTitle("Library")
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                importTracks(result)
            }
            .alert(
                "Buat Playlist",
                isPresented: $showCreatePlaylist
            ) {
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
                "Tambahkan ke playlist",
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
                configureRemoteCommands()
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: .AVPlayerItemDidPlayToEndTime
                )
            ) { notification in
                handleTrackFinished(notification)
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Player Interface

    private func playerPanel(_ track: Track) -> some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .fill(
                        LinearGradient(
                            colors: [.purple, .black, .indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Image(systemName: "waveform")
                    .font(.system(size: 75))
                    .foregroundStyle(.white)
            }
            .frame(height: 180)

            Text(track.title)
                .font(.title3.bold())
                .lineLimit(1)

            Text("FYsound Music Player")
                .font(.caption)
                .foregroundStyle(.secondary)

            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                VStack(spacing: 5) {
                    Slider(
                        value: Binding(
                            get: {
                                isSeeking
                                ? seekValue
                                : currentPosition()
                            },
                            set: {
                                seekValue = $0
                            }
                        ),
                        in: 0...duration,
                        onEditingChanged: { editing in
                            isSeeking = editing

                            if !editing {
                                player?.seek(
                                    to: CMTime(
                                        seconds: seekValue,
                                        preferredTimescale: 600
                                    )
                                ) { _ in
                                    updateNowPlaying()
                                }
                            }
                        }
                    )
                    .tint(.purple)

                    HStack {
                        Text(
                            timeText(
                                isSeeking
                                ? seekValue
                                : currentPosition()
                            )
                        )

                        Spacer()

                        Text(timeText(duration))
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 25) {
                Button {
                    shuffle.toggle()
                } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(
                            shuffle ? .purple : .white
                        )
                }

                Button {
                    previousTrack()
                } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.title2)
                }

                Button {
                    togglePlayback()
                } label: {
                    Image(
                        systemName: isPlaying
                        ? "pause.circle.fill"
                        : "play.circle.fill"
                    )
                    .font(.system(size: 52))
                    .foregroundStyle(.purple)
                }

                Button {
                    nextTrack()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.title2)
                }

                Button {
                    repeatMode = (repeatMode + 1) % 3
                } label: {
                    Image(
                        systemName: repeatMode == 1
                        ? "repeat.1" : "repeat"
                    )
                    .foregroundStyle(
                        repeatMode == 0 ? .white : .purple
                    )
                }
            }
            .buttonStyle(.plain)

            Text(
                repeatMode == 0
                ? "Repeat: Off"
                : repeatMode == 1
                ? "Repeat: One"
                : "Repeat: All"
            )
            .font(.caption2)
            .foregroundStyle(.secondary)

            Button {
                toggleFavorite(track)
            } label: {
                Label(
                    favorites.contains(track.fileName)
                    ? "Hapus dari Favorit"
                    : "Tambah Favorit",
                    systemImage: favorites.contains(track.fileName)
                    ? "heart.fill" : "heart"
                )
                .foregroundStyle(.pink)
            }
        }
        .padding()
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 20))
    }

    private func currentPosition() -> Double {
        let value = player?.currentTime().seconds ?? 0
        return value.isFinite ? max(0, value) : 0
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite else {
            return "0:00"
        }

        let value = max(0, Int(seconds))
        return "\(value / 60):\(String(format: "%02d", value % 60))"
    }

    // MARK: - Track Rows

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
                    Label(
                        "Tambah ke Playlist",
                        systemImage: "plus"
                    )
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.white)
            }
        }
    }

    // MARK: - Saved Data

    private func loadData() {
        let defaults = UserDefaults.standard

        let folder = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]
     
if let data = defaults.data(forKey: tracksDataKey),
   let savedTracks = try? JSONDecoder().decode([Track].self, from: data) {
    tracks = savedTracks.filter { track in
        if track.streamURL != nil {
            return true
        }
        return FileManager.default.fileExists(atPath: track.url.path)
    }
} else {
    // Memuat lagu lokal dari format penyimpanan lama
    tracks = (
        defaults.stringArray(forKey: tracksKey) ?? []
    ).compactMap { name in
        let url = folder.appendingPathComponent(name)

        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }

        return Track(
            title: url.deletingPathExtension().lastPathComponent,
            fileName: name
        )
    }
}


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
        guard let data = try? JSONEncoder().encode(playlists) else {
            return
        }

        UserDefaults.standard.set(
            data,
            forKey: playlistsKey
        )
    }

    // MARK: - Playlists

    private func createPlaylist() {
        let name = newPlaylistName.trimmingCharacters(
            in: .whitespacesAndNewlines
        )

        guard !name.isEmpty else {
            return
        }

        playlists.append(
            MusicPlaylist(
                name: name,
                trackFileNames: []
            )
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
        }) else {
            return
        }

        if !playlists[index].trackFileNames.contains(
            track.fileName
        ) {
            playlists[index].trackFileNames.append(
                track.fileName
            )
            savePlaylists()
        }
    }

    private func removeFromPlaylist(
        _ track: Track,
        _ playlist: MusicPlaylist
    ) {
        guard let index = playlists.firstIndex(where: {
            $0.id == playlist.id
        }) else {
            return
        }

        playlists[index].trackFileNames.removeAll {
            $0 == track.fileName
        }

        savePlaylists()
    }

    // MARK: - Favorites

    private func toggleFavorite(_ track: Track) {
        if favorites.contains(track.fileName) {
            favorites.remove(track.fileName)
        } else {
            favorites.insert(track.fileName)
        }

        saveFavorites()
    }

    // MARK: - Import Music

    private func importTracks(
        _ result: Result<[URL], Error>
    ) {
        guard case .success(let urls) = result else {
            return
        }

        let folder = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]

        for url in urls {
            let access = url.startAccessingSecurityScopedResource()

            defer {
                if access {
                    url.stopAccessingSecurityScopedResource()
                }
            }

            let destination = folder.appendingPathComponent(
                url.lastPathComponent
            )

            do {
                if !FileManager.default.fileExists(
                    atPath: destination.path
                ) {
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
                            title: destination
                                .deletingPathExtension()
                                .lastPathComponent,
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

    // MARK: - Audio Playback

    private func play(_ track: Track) {
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                mode: .default
            )

            try AVAudioSession.sharedInstance().setActive(true)

            player?.pause()
            player = AVPlayer(url: track.url)
            currentTrack = track

            player?.play()
            isPlaying = true

            updateNowPlaying()
        } catch {
            print("Playback error: \(error)")
        }
    }

    private func togglePlayback() {
        guard let player else {
            return
        }

        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }

        updateNowPlaying()
    }

    private func nextTrack() {
        guard !tracks.isEmpty else {
            return
        }

        if shuffle {
            let choices = tracks.filter {
                $0.fileName != currentTrack?.fileName
            }

            if let next = choices.randomElement() {
                play(next)
            } else if repeatMode == 2,
                      let currentTrack {
                play(currentTrack)
            }
            return
        }

        guard let currentTrack,
              let index = tracks.firstIndex(of: currentTrack) else {
            play(tracks[0])
            return
        }

        let nextIndex = index + 1

        if nextIndex < tracks.count {
            play(tracks[nextIndex])
        } else if repeatMode == 2 {
            play(tracks[0])
        } else {
            isPlaying = false
            player?.pause()
            updateNowPlaying()
        }
    }

    private func previousTrack() {
        guard !tracks.isEmpty else {
            return
        }

        guard let currentTrack,
              let index = tracks.firstIndex(of: currentTrack) else {
            play(tracks[0])
            return
        }

        if index > 0 {
            play(tracks[index - 1])
        } else if repeatMode == 2 {
            play(tracks[tracks.count - 1])
        } else {
            player?.seek(to: .zero)
            updateNowPlaying()
        }
    }

    // MARK: - Automatic Repeat

    private func handleTrackFinished(
        _ notification: Notification
    ) {
        guard let finishedItem = notification.object as? AVPlayerItem,
              let currentItem = player?.currentItem,
              finishedItem === currentItem else {
            return
        }

        if repeatMode == 1 {
            player?.seek(to: .zero) { _ in
                player?.play()
            }

            isPlaying = true
            updateNowPlaying()
        } else if repeatMode == 2 || shuffle {
            nextTrack()
        } else {
            isPlaying = false
            updateNowPlaying()
        }
    }

    // MARK: - Lock Screen and Control Center

    private func configureRemoteCommands() {
        guard !remoteCommandsConfigured else {
            return
        }

        remoteCommandsConfigured = true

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

        commands.togglePlayPauseCommand.addTarget { _ in
            togglePlayback()
            return .success
        }

        commands.nextTrackCommand.addTarget { _ in
            nextTrack()
            return .success
        }

        commands.previousTrackCommand.addTarget { _ in
            previousTrack()
            return .success
        }

        commands.changePlaybackPositionCommand.addTarget { event in
            guard let positionEvent =
                event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }

            player?.seek(
                to: CMTime(
                    seconds: positionEvent.positionTime,
                    preferredTimescale: 600
                )
            )

            updateNowPlaying()
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            return
        }

        let elapsed = currentPosition()

        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: "FYsound",
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPMediaItemPropertyPlaybackDuration: duration
        ]
    }
}
