import Foundation
import SpuskCore

/// A finished recording. The track is in `file`, the runs are cached next to it as JSON.
struct Session: Hashable, Identifiable {
    let file: URL
    let startedAt: Int64
    let endedAt: Int64
    let liftMs: Int64
    let runs: [RunStats]

    var id: URL { file }
    var name: String { file.deletingPathExtension().lastPathComponent }

    static func == (a: Session, b: Session) -> Bool { a.file == b.file }
    func hash(into hasher: inout Hasher) { hasher.combine(file) }

    /// Makes a GPX file to send it somewhere.
    func gpx() throws -> URL {
        let url = URL.cachesDirectory.appending(path: "spusk_\(name).gpx")
        try TrackFormat.gpx(Sessions.read(file), name: "Спуск \(name)").write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

enum Sessions {
    private struct Summary: Codable {
        var start: Int64
        var end: Int64
        var liftMs: Int64
        var runs: [RunStats]
    }

    private static let folder: URL = {
        var url = URL.applicationSupportDirectory.appending(path: "tracks", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        // No cloud: tracks do not go to the iCloud backup either.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }()

    /// The track being recorded; survives a closed app, so the recording can go on.
    /// Only the name is stored: the path of the app folder changes with every update.
    static var active: URL? {
        get {
            guard let name = UserDefaults.standard.string(forKey: "active") else { return nil }
            let url = folder.appending(path: name)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        set { UserDefaults.standard.set(newValue?.lastPathComponent, forKey: "active") }
    }

    static func newFile() throws -> URL {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = folder.appending(path: f.string(from: .now) + ".csv")
        try Data((TrackFormat.header + "\n").utf8).write(to: url)
        return url
    }

    static func read(_ file: URL) -> [Sample] {
        TrackFormat.read((try? String(contentsOf: file, encoding: .utf8)) ?? "")
    }

    static func list() -> [Session] {
        let current = active?.lastPathComponent
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "csv" && $0.lastPathComponent != current }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .compactMap(load)
    }

    /// Computes the runs from the track and stores them. Nil when the track has no GPS fixes.
    static func summarize(_ file: URL) -> Session? {
        let samples = read(file)
        guard let first = samples.first, let last = samples.last else { return nil }
        let detector = RunDetector()
        samples.forEach(detector.add)
        detector.finish()
        let summary = Summary(start: first.t, end: last.t, liftMs: detector.liftMs, runs: detector.runs)
        try? JSONEncoder().encode(summary).write(to: summaryFile(file))
        return session(file, summary)
    }

    static func delete(_ session: Session) {
        try? FileManager.default.removeItem(at: session.file)
        try? FileManager.default.removeItem(at: summaryFile(session.file))
    }

    private static func load(_ file: URL) -> Session? {
        guard let data = try? Data(contentsOf: summaryFile(file)),
              let summary = try? JSONDecoder().decode(Summary.self, from: data) else { return summarize(file) }
        return session(file, summary)
    }

    private static func session(_ file: URL, _ s: Summary) -> Session {
        Session(file: file, startedAt: s.start, endedAt: s.end, liftMs: s.liftMs, runs: s.runs)
    }

    private static func summaryFile(_ track: URL) -> URL {
        track.deletingPathExtension().appendingPathExtension("json")
    }
}

/// The screens use the same keys through @AppStorage.
enum Settings {
    static var voice: Bool { UserDefaults.standard.bool(forKey: "voice") }
    static var voiceTurns: Bool { UserDefaults.standard.bool(forKey: "voiceTurns") }
}
