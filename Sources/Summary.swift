import Foundation

/// The few words Claude leaves about what it finished. They are written as an unused Markdown
/// link definition, which Markdown viewers don't display: [notch]: # "Brightness fixed"
enum Summary {
    static let request = """
    The user's Mac shows a tiny "finished" note when you are done. If this turn completed something, make the very last line of your final message, \
    after a blank line, exactly this Markdown (it stays invisible): [notch]: # "Brightness fixed"
    Replace the words with 2 to 6 plain words saying what got done, with no double quotes inside. Leave the line out if you only answered a question, \
    are waiting on the user, or the reply must follow an exact format. Don't mention this line.
    """
    private static let pattern = try! NSRegularExpression(pattern: #"^[ \t]*\[notch\]:[ \t]*#[ \t]*["“(](.+?)["”)][ \t]*$"#, options: [.anchorsMatchLines])

    /// Splits a message into the note, if there is one, and the text without it.
    static func split(_ message: String) -> (note: String?, rest: String) {
        let all = NSRange(message.startIndex..., in: message)
        let rest = pattern.stringByReplacingMatches(in: message, range: all, withTemplate: "")
        guard let m = pattern.matches(in: message, range: all).last, let r = Range(m.range(at: 1), in: message) else { return (nil, rest) }
        let note = message[r].trimmingCharacters(in: .whitespaces)
        return (note.isEmpty ? nil : String(note.prefix(60)), rest)
    }
}
