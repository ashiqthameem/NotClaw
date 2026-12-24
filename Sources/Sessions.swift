import Foundation

/// One Claude Code session that is busy right now.
struct Session: Codable, Equatable {
    var start: Date
    var title: String
    var transcript: String
    var waiting: Date?          // set while Claude is waiting for the user's answer
}

/// Hooks say when a turn starts and ends. An interrupted turn sends no "end",
/// so the end of the session's transcript is checked as well.
enum Transcript {
    static let marker = "[Request interrupted by user"

    static func modified(_ path: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    static func interrupted(_ path: String, since start: Date) -> Bool {
        guard let f = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? f.close() }
        let end = (try? f.seekToEnd()) ?? 0
        try? f.seek(toOffset: end > 65_536 ? end - 65_536 : 0)
        let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        for line in String(decoding: (try? f.readToEnd()) ?? Data(), as: UTF8.self).split(separator: "\n").reversed() {
            guard let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let type = o["type"] as? String, type == "user" || type == "assistant" else { continue }
            guard type == "user", let at = (o["timestamp"] as? String).flatMap(iso.date), at > start else { return false }
            let content = (o["message"] as? [String: Any])?["content"]
            let texts = (content as? String).map { [$0] } ?? (content as? [[String: Any]])?.compactMap { $0["text"] as? String } ?? []
            return texts.contains { $0.hasPrefix(marker) }
        }
        return false
    }
}
