import Foundation
import SwiftUI

struct ArchiveAudioResult: Identifiable {
    let id: String
    let title: String
    let creator: String
    let streamURL: URL
}

enum ArchiveMusicService {
    static func search(_ rawQuery: String) async throws -> [ArchiveAudioResult] {
        let query = rawQuery
            .components(separatedBy: CharacterSet.alphanumerics.union(.whitespaces).inverted)
            .joined()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard !query.isEmpty else { return [] }

        var components = URLComponents(string: "https://archive.org/advancedsearch.php")!
        components.queryItems = [
            URLQueryItem(name: "q", value: "collection:opensource_audio AND mediatype:audio AND (title:(\(query)) OR creator:(\(query)))"),
            URLQueryItem(name: "fl[]", value: "identifier"),
            URLQueryItem(name: "fl[]", value: "title"),
            URLQueryItem(name: "fl[]", value: "creator"),
            URLQueryItem(name: "rows", value: "8"),
            URLQueryItem(name: "output", value: "json")
        ]

        let (data, response) = try await URLSession.shared.data(from: components.url!)
        try validate(response)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let responseObject = root?["response"] as? [String: Any]
        let documents = responseObject?["docs"] as? [[String: Any]] ?? []
        var results: [ArchiveAudioResult] = []

        for document in documents {
            guard let identifier = document["identifier"] as? String,
                  let title = document["title"] as? String else { continue }

            let creator: String
            if let creators = document["creator"] as? [String] {
                creator = creators.joined(separator: ", ")
            } else {
                creator = document["creator"] as? String ?? "Artis tidak diketahui"
            }

            if let streamURL = try? await playableURL(for: identifier) {
                results.append(ArchiveAudioResult(
                    id: identifier,
                    title: title,
                    creator: creator,
                    streamURL: streamURL
                ))
            }
        }
        return results
    }

    private static func playableURL(for identifier: String) async throws -> URL? {
        let metadataURL = URL(string: "https://archive.org/metadata/\(identifier)")!
        let (data, response) = try await URLSession.shared.data(from: metadataURL)
        try validate(response)
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let files = root?["files"] as? [[String: Any]] ?? []
        let allowed = ["mp3", "m4a", "ogg", "opus", "flac", "wav"]

        let filesFound: [String] = files.compactMap { file in
            guard let name = file["name"] as? String else { return nil }
            let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
            return allowed.contains(ext) && !name.hasPrefix("__") ? name : nil
        }

        let sorted = filesFound.sorted { lhs, rhs in
            let rank = ["mp3": 0, "m4a": 1, "ogg": 2, "opus": 3, "flac": 4, "wav": 5]
            let left = rank[URL(fileURLWithPath: lhs).pathExtension.lowercased()] ?? 99
            let right = rank[URL(fileURLWithPath: rhs).pathExtension.lowercased()] ?? 99
            return left < right
        }

        guard let fileName = sorted.first,
              let encodedName = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
            return nil
        }
        return URL(string: "https://archive.org/download/\(identifier)/\(encodedName)")
    }

    private static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}

struct OnlineMusicSearchView: View {
    let onPlay: (String, URL) -> Void
    @State private var query = ""
    @State private var results: [ArchiveAudioResult] = []
    @State private var isLoading = false
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("Cari judul lagu atau artis", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit { Task { await search() } }

                Button {
                    Task { await search() }
                } label: {
                    if isLoading { ProgressView() } else { Text("Cari") }
                }
                .disabled(isLoading || query.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Text("Katalog audio gratis dari Internet Archive. Ketersediaan dan hak penggunaan mengikuti ketentuan tiap rekaman.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ForEach(results) { item in
                HStack(spacing: 10) {
                    Image(systemName: "waveform")
                        .foregroundStyle(.purple)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(2)
                        Text(item.creator)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button("Putar") {
                        onPlay(item.title, item.streamURL)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(.vertical, 6)
    }

    @MainActor
    private func search() async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        isLoading = true
        message = nil
        results = []
        do {
            results = try await ArchiveMusicService.search(term)
            if results.isEmpty {
                message = "Belum ada hasil yang bisa diputar. Coba kata kunci lain."
            }
        } catch {
            message = "Pencarian gagal. Periksa koneksi internet lalu coba lagi."
        }
        isLoading = false
    }
}
