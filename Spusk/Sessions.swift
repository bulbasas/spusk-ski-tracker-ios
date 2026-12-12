import Foundation
import SpuskCore

/// A finished recording. The track is in `file`, the runs are cached next to it as JSON.
struct Session: Hashable, Identifiable {
    let file: URL
    let startedAt: Int64
    let endedAt: Int64
    let liftMs: Int64
    let runs: [RunStats]
    let hidden: [Int64]   // start times of the runs that the user removed
    let rides: Int        // rides in a car or a bus that were left out

    var id: URL { file }
    var name: String { file.deletingPathExtension().lastPathComponent }
    var stats: DayStats { DayStats(start: startedAt, runs: runs) }

    static func == (a: Session, b: Session) -> Bool { a.file == b.file && a.runs == b.runs }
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
        var version: Int?
        var start: Int64
        var end: Int64
        var liftMs: Int64
        var runs: [RunStats]
        var hidden: [Int64]?
        var rides: Int?
    }

    /// Of the way the runs are counted: an older summary is counted again. 2: rides are left out.
    private static let version = 2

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

    /// Tracks are named by the time they began.
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return f
    }()

    static func newFile() throws -> URL {
        let url = folder.appending(path: stamp.string(from: .now) + ".csv")
        try Data((TrackFormat.header + "\n").utf8).write(to: url)
        return url
    }

    static func read(_ file: URL) -> [Sample] {
        TrackFormat.read((try? String(contentsOf: file, encoding: .utf8)) ?? "")
    }

    /// The finished tracks, the newest first.
    static var files: [URL] {
        let current = active?.lastPathComponent
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "csv" && $0.lastPathComponent != current }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static func list() -> [Session] { files.compactMap(load) }

    /// Counts the runs from the track and stores them. Nil when the track has no GPS fixes.
    static func summarize(_ file: URL, hidden: [Int64] = []) -> Session? {
        guard let day = Day(read(file), hidden: Set(hidden)) else { return nil }
        let summary = Summary(
            version: version, start: day.start, end: day.end, liftMs: day.liftMs, runs: day.runs, hidden: hidden,
            rides: day.rides
        )
        try? JSONEncoder().encode(summary).write(to: summaryFile(file))
        return session(file, summary)
    }

    /// Adds tracks of this app and GPX files of other apps to the history. Returns how many were new.
    static func add(_ files: [URL]) -> Int {
        var starts = Self.files.compactMap { stamp.date(from: $0.deletingPathExtension().lastPathComponent) }
        var added = 0
        for file in files {
            let allowed = file.startAccessingSecurityScopedResource()
            defer { if allowed { file.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            let samples = file.pathExtension.lowercased() == "csv" ? TrackFormat.read(text) : TrackFormat.fromGPX(text)
            guard let first = samples.first else { continue }
            // The file is named a little before the first fix, so the same day is one that began within ten minutes.
            let start = Date(ms: first.t)
            if starts.contains(where: { abs($0.timeIntervalSince(start)) < 600 }) { continue }
            let lines = [TrackFormat.header] + samples.map(TrackFormat.line)
            let url = folder.appending(path: stamp.string(from: start) + ".csv")
            guard (try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url)) != nil else { continue }
            starts.append(start)
            added += 1
        }
        return added
    }

    static func delete(_ session: Session) {
        try? FileManager.default.removeItem(at: session.file)
        try? FileManager.default.removeItem(at: summaryFile(session.file))
    }

    private static func load(_ file: URL) -> Session? {
        guard let data = try? Data(contentsOf: summaryFile(file)),
              let summary = try? JSONDecoder().decode(Summary.self, from: data) else { return summarize(file) }
        return summary.version == version ? session(file, summary) : summarize(file, hidden: summary.hidden ?? [])
    }

    private static func session(_ file: URL, _ s: Summary) -> Session {
        Session(
            file: file, startedAt: s.start, endedAt: s.end, liftMs: s.liftMs, runs: s.runs, hidden: s.hidden ?? [],
            rides: s.rides ?? 0
        )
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
