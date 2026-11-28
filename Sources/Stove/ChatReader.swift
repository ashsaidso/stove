import Foundation

/// A Claude Code chat, as the panel shows it.
struct Chat: Equatable {
    let id: String              // the Claude app's own id, "local_…"
    let title: String
    let project: String         // the project folder's name, or "Quick chats"
    let projectKey: String      // the folder's path ("quick" for quick chats): picks the project's colour
    let lastActive: Date
    let working: Bool           // Claude is in the middle of a turn, or work it started is still running
    let background: Bool        // …and that's only background work (agents, commands): its turn already ended
    let waiting: Bool           // Claude finished and is waiting on you

    /// The Claude app's link that opens this chat inside the app.
    var link: URL { URL(string: "claude://claude.ai/epitaxy/\(id)")! }
}

/// Reads what the Claude desktop app saves about Claude Code chats. Read-only: it never writes anything.
///
/// - `~/Library/Application Support/Claude/claude-code-sessions/<account>/<org>/local_*.json`: one small record
///   per chat (title, folder, last activity, the after-turn status). Each is parsed again only when it changes.
/// - `~/.claude/projects/<folder>/<id>.jsonl`: Claude Code's transcript. Its date is checked; when it changed in the
///   last 15 minutes its end is read, to tell whether Claude is mid-turn.
/// - Work Claude left running in the background after its turn ended counts too: agents and workflow agents
///   (their own transcripts in `<id>/subagents/`) and background commands (noted in the chat's transcript).
final class ChatReader {
    private let fm = FileManager.default
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private var recordsDir: URL { home.appending(path: "Library/Application Support/Claude/claude-code-sessions") }
    private var transcriptsDir: URL { home.appending(path: ".claude/projects") }

    /// A turn with no new line for this long counts as stopped (long builds and tests stay quiet for a while).
    private let workingWindow: TimeInterval = 15 * 60
    private static let scratchMark = "/Library/Application Support/Claude/scratch-workspaces/"
    private static let worktreeMark = "/.claude/worktrees/"
    private static let waitingStatuses: Set<String> = ["blocked", "needs_input", "waiting", "awaiting_input"]

    private struct Record {
        let id: String
        let title: String
        let home: String        // the project folder (a worktree counts as its repository), "" for quick chats
        let transcript: URL?
        let lastActive: Date
        let archived: Bool
        let waitingHint: Bool   // the app's after-turn summary says Claude needs you
    }

    private var records: [String: (modified: Date, record: Record)] = [:]
    private var turns: [String: (modified: Date, open: Bool, lastAt: Date)] = [:]
    /// Background commands per transcript: where reading stopped, and the ones that haven't reported back.
    private struct Commands {
        var modified = Date.distantPast
        var offset: UInt64 = 0
        var running: [String: (since: Date, output: String?)] = [:]
    }
    private var commands: [String: Commands] = [:]
    private let isoDate: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Every chat that isn't archived, newest first. `nil` when the Claude app's records can't be found.
    func chats() -> [Chat]? {
        guard let files = currentScope() else { return nil }
        let now = Date()
        var out: [Chat] = []
        for (url, modified) in files {
            guard let r = record(at: url, modified: modified), !r.archived else { continue }
            let quick = r.home.isEmpty || r.home.contains(Self.scratchMark)
            let activity = self.activity(r.transcript, now: now)
            let working = activity != .idle
            out.append(Chat(id: r.id, title: r.title,
                            project: quick ? "Quick chats" : URL(fileURLWithPath: r.home).lastPathComponent,
                            projectKey: quick ? "quick" : r.home, lastActive: r.lastActive,
                            working: working, background: activity == .background, waiting: !working && r.waitingHint))
        }
        let live = Set(files.map(\.url.path))
        if records.count > live.count { records = records.filter { live.contains($0.key) } }
        return out.sorted { $0.lastActive > $1.lastActive }
    }

    /// The app keeps one folder of records per account and organization; the one with the newest activity is
    /// what its sidebar shows. Which one that is gets re-checked once a minute; in between only it is listed.
    private var scope: (dir: URL, checked: Date)?

    private func currentScope() -> [(url: URL, modified: Date)]? {
        if let s = scope, Date().timeIntervalSince(s.checked) < 60, let files = list(s.dir) { return files }
        guard let accounts = try? fm.contentsOfDirectory(atPath: recordsDir.path) else { return nil }
        var best: (dir: URL, files: [(url: URL, modified: Date)], newest: Date)?
        for account in accounts {
            let accountDir = recordsDir.appending(path: account)
            guard let orgs = try? fm.contentsOfDirectory(atPath: accountDir.path) else { continue }
            for org in orgs {
                let dir = accountDir.appending(path: org)
                guard let files = list(dir), let newest = files.map(\.modified).max() else { continue }
                if best == nil || newest > best!.newest { best = (dir, files, newest) }
            }
        }
        guard let best else { return nil }
        scope = (best.dir, Date())
        return best.files
    }

    private func list(_ dir: URL) -> [(url: URL, modified: Date)]? {
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return nil }
        return items
            .filter { $0.lastPathComponent.hasPrefix("local_") && $0.pathExtension == "json" }
            .map { (url: $0, modified: modifiedDate($0) ?? .distantPast) }
    }

    private func record(at url: URL, modified: Date) -> Record? {
        if let cached = records[url.path], cached.modified == modified { return cached.record }
        return autoreleasepool { () -> Record? in
            guard let raw = try? Data(contentsOf: url, options: .mappedIfSafe),
                  let d = ((try? JSONSerialization.jsonObject(with: Self.slim(raw))) ?? (try? JSONSerialization.jsonObject(with: raw))) as? [String: Any],
                  let id = d["sessionId"] as? String else { return nil }
            var home = (d["originCwd"] as? String) ?? (d["cwd"] as? String) ?? ""
            if let range = home.range(of: Self.worktreeMark) { home = String(home[..<range.lowerBound]) }
            let summary = d["postTurnSummary"] as? [String: Any] ?? [:]
            let needs = summary["needs_action"] as? String ?? ""
            let millis = (d["lastActivityAt"] as? Double) ?? (d["createdAt"] as? Double) ?? 0
            var transcript: URL?
            if let cwd = d["cwd"] as? String, let cliID = d["cliSessionId"] as? String {
                // A chat opened through a folder alias keeps its transcript under the real folder's name.
                let real = (d["folderPlace"] as? [String: Any])?["realPath"] as? String
                let folders = [cwd, real, URL(fileURLWithPath: cwd).resolvingSymlinksInPath().path].compactMap { $0 }
                let candidates = folders.map { transcriptsDir.appending(path: Self.folderName($0)).appending(path: "\(cliID).jsonl") }
                transcript = candidates.first { fm.fileExists(atPath: $0.path) } ?? candidates[0]
            }
            let r = Record(
                id: id,
                title: (d["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Untitled chat",
                home: home,
                transcript: transcript,
                lastActive: Date(timeIntervalSince1970: millis / 1000),
                archived: d["isArchived"] as? Bool ?? false,
                waitingHint: !needs.isEmpty || Self.waitingStatuses.contains(summary["status_category"] as? String ?? "")
            )
            records[url.path] = (modified, r)
            return r
        }
    }

    /// `--list`: every chat active in the last 12 hours and why it does or doesn't count as working. For debugging.
    func explain() -> [String] {
        guard let files = currentScope() else { return ["no chat records found"] }
        let now = Date()
        var out: [(Date, String)] = []
        for (url, modified) in files {
            guard let r = record(at: url, modified: modified), !r.archived, let file = r.transcript,
                  let m = modifiedDate(file), now.timeIntervalSince(m) < 12 * 3600 else { continue }
            let turn = now.timeIntervalSince(m) < workingWindow && turnOpen(file, modified: m, agent: false, now: now)
            let cmds = commandsRunning(file, modified: m, now: now)
            let agents = agentsRunning(file, now: now)
            let left = commands[file.path]?.running.keys.sorted().joined(separator: ",") ?? ""
            out.append((m, "\(r.title.prefix(40)) | turn \(turn) | commands \(cmds) [\(left)] | agents \(agents)"))
        }
        return out.sorted { $0.0 > $1.0 }.map(\.1)
    }

    /// A record also carries a few big settings blobs the panel never needs (the MCP servers' settings alone can be
    /// ~400 KB); they're swapped for null before parsing, so reading every record costs a fraction. If anything
    /// looks off, the whole record is parsed instead.
    private static let bulky = ["remoteMcpServersConfig", "promptAppendSnapshot", "backgroundTaskSuggestions"].map { Data("\"\($0)\":".utf8) }

    static func slim(_ raw: Data) -> Data {
        var out = raw
        for key in bulky {
            guard let at = find(key, in: out).first, let end = valueEnd(out, from: at + key.count) else { continue }
            out.replaceSubrange((at + key.count)..<end, with: Data("null".utf8))
        }
        return out
    }

    /// Where the JSON value starting at `from` ends (strings, nesting and escapes respected).
    private static func valueEnd(_ d: Data, from: Data.Index) -> Data.Index? {
        d.withUnsafeBytes { (p: UnsafeRawBufferPointer) -> Data.Index? in
            let b = p.bindMemory(to: UInt8.self)
            var i = from - d.startIndex
            var depth = 0, inString = false
            while i < b.count {
                let c = b[i]
                if inString {
                    if c == 0x5C { i += 2; continue }                       // an escaped character
                    if c == 0x22 { inString = false; if depth == 0 { return d.startIndex + i + 1 } }
                } else {
                    switch c {
                    case 0x22: inString = true
                    case 0x7B, 0x5B: depth += 1                              // { [
                    case 0x7D, 0x5D:                                         // } ]
                        if depth == 0 { return d.startIndex + i }            // a bare value, ended by its parent
                        depth -= 1
                        if depth == 0 { return d.startIndex + i + 1 }
                    case 0x2C: if depth == 0 { return d.startIndex + i }     // , after a bare value
                    default: break
                    }
                }
                i += 1
            }
            return nil
        }
    }

    // MARK: Is Claude working?

    /// Working means the chat's turn is still open, or work it started in the background (agents, workflow agents,
    /// background commands) hasn't finished. Anything with no sign of life for 15 minutes counts as stopped.
    private enum Activity { case idle, turn, background }

    private func activity(_ file: URL?, now: Date) -> Activity {
        guard let file, let modified = modifiedDate(file) else { return .idle }
        let quiet = now.timeIntervalSince(modified)
        // Background work is started from the chat, so a chat quiet for half a day has none.
        guard quiet < 12 * 3600 else { return .idle }
        let commandsLeft = commandsRunning(file, modified: modified, now: now)   // keeps its reading up to date
        if quiet < workingWindow, turnOpen(file, modified: modified, agent: false, now: now) { return .turn }
        return commandsLeft || agentsRunning(file, now: now) ? .background : .idle
    }

    private func turnOpen(_ file: URL, modified: Date, agent: Bool, now: Date) -> Bool {
        if let c = turns[file.path], c.modified == modified {
            return c.open && now.timeIntervalSince(c.lastAt) < workingWindow
        }
        if turns.count > 4000 { turns.removeAll() }
        let state = autoreleasepool { lastTurnState(file, agent: agent) }
        turns[file.path] = (modified, state.open, state.lastAt)
        return state.open && now.timeIntervalSince(state.lastAt) < workingWindow
    }

    /// The latest turn line (user, assistant or system, with a time) and whether that turn ended. Reads the last
    /// 64 KB, or 1 MB when a long line (an image, a big tool result) hides it. An agent's lines are all
    /// "sidechain" lines; in a chat's own transcript those are skipped.
    private func lastTurnState(_ file: URL, agent: Bool) -> (open: Bool, lastAt: Date) {
        let marker = Data("\"timestamp\"".utf8)
        for bytes in [64 * 1024, 1024 * 1024] {
            for line in tailLines(file, bytes: bytes) {
                guard line.range(of: marker) != nil,
                      let d = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                      agent || d["isSidechain"] as? Bool != true,
                      let type = d["type"] as? String, ["user", "assistant", "system"].contains(type),
                      let stamp = d["timestamp"] as? String, let at = isoDate.date(from: stamp)
                else { continue }
                let stop = (d["message"] as? [String: Any])?["stop_reason"] as? String
                let subtype = d["subtype"] as? String
                let ended = (type == "system" && (subtype == "stop_hook_summary" || subtype == "turn_duration"))
                    || (type == "assistant" && (stop == "end_turn" || stop == "stop_sequence"))
                return (!ended, at)
            }
        }
        return (false, .distantPast)
    }

    /// Agents (and workflow agents) keep their own transcripts beside the chat's, in `<id>/subagents/` and
    /// `<id>/subagents/workflows/<run>/`. One is running when it changed in the last 15 minutes, its little card
    /// (`.meta.json`) doesn't say "finished", and its own turn is open.
    private func agentsRunning(_ file: URL, now: Date) -> Bool {
        let dir = file.deletingPathExtension().appending(path: "subagents")
        var dirs = [dir]
        if let runs = try? fm.contentsOfDirectory(at: dir.appending(path: "workflows"), includingPropertiesForKeys: nil) { dirs += runs }
        for d in dirs {
            guard let items = try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for f in items where f.pathExtension == "jsonl" {
                guard let m = modifiedDate(f), now.timeIntervalSince(m) < workingWindow else { continue }
                let card = f.deletingPathExtension().appendingPathExtension("meta.json")
                if let data = try? Data(contentsOf: card),
                   let meta = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   meta["finished"] as? Bool == true { continue }
                if turnOpen(f, modified: m, agent: true, now: now) { return true }
            }
        }
        return false
    }

    /// Background commands: when one starts, the chat's transcript gets "Command running in background with ID: …"
    /// (and where its output goes); when it ends, a task notification with that id. One counts while it hasn't
    /// reported back and it started, or its output grew, in the last 15 minutes. Only new bytes are read.
    private func commandsRunning(_ file: URL, modified: Date, now: Date) -> Bool {
        var state = commands[file.path] ?? Commands()
        if state.modified != modified {
            state.modified = modified
            autoreleasepool { scanCommands(file, into: &state) }
            commands[file.path] = state
        }
        for (_, c) in state.running {
            if now.timeIntervalSince(c.since) < workingWindow { return true }
            if let out = c.output, let m = modifiedDate(URL(fileURLWithPath: out)), now.timeIntervalSince(m) < workingWindow { return true }
        }
        return false
    }

    private static let launchMarker = Data("Command running in background with ID: ".utf8)
    private static let doneMarker = Data("<task-id>".utf8)

    private func scanCommands(_ file: URL, into state: inout Commands) {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        if state.offset > size { state = Commands(modified: state.modified) }        // the file was rewritten
        var start = state.offset
        let first = start == 0
        if first, size > 1_000_000 { start = size - 1_000_000 }                      // first look: the last 1 MB
        guard size > start else { return }
        try? handle.seek(toOffset: start)
        guard var data = try? handle.read(upToCount: Int(size - start)), let end = data.lastIndex(of: 0x0A) else { return }
        // Whole lines only: the last one may still be being written, and a first look may start mid-line.
        state.offset = start + UInt64(end - data.startIndex + 1)
        data = data[data.startIndex...end]
        if first, start > 0, let cut = data.firstIndex(of: 0x0A) { data = data[(cut + 1)...] }
        // Only the few lines that mention a background command are looked at (found with memmem, which is fast).
        for at in Self.find(Self.launchMarker, in: data) {
            let lineStart = data[..<at].lastIndex(of: 0x0A).map { $0 + 1 } ?? data.startIndex
            let lineEnd = data[at...].firstIndex(of: 0x0A) ?? data.endIndex
            launches(in: Data(data[lineStart..<lineEnd]), into: &state)
        }
        for at in Self.find(Self.doneMarker, in: data) {
            var i = at + Self.doneMarker.count
            while i < data.endIndex, isIDByte(data[i]) { i += 1 }
            if let id = String(data: data[(at + Self.doneMarker.count)..<i], encoding: .utf8), !id.isEmpty { state.running[id] = nil }
        }
        // Forget ones that never reported back (the app quit) once they've been silent for a day.
        state.running = state.running.filter { Date().timeIntervalSince($0.value.since) < 86400 }
    }

    /// Where `needle` occurs in `data` (as indices of `data`).
    private static func find(_ needle: Data, in data: Data) -> [Data.Index] {
        var hits: [Data.Index] = []
        data.withUnsafeBytes { (hay: UnsafeRawBufferPointer) in
            needle.withUnsafeBytes { (n: UnsafeRawBufferPointer) in
                guard let base = hay.baseAddress, let nb = n.baseAddress else { return }
                var offset = 0
                while offset < hay.count, let p = memmem(base + offset, hay.count - offset, nb, n.count) {
                    let at = base.distance(to: p)
                    hits.append(data.startIndex + at)
                    offset = at + n.count
                }
            }
        }
        return hits
    }

    private func isIDByte(_ b: UInt8) -> Bool { (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || b == 0x5F || b == 0x2D }

    /// The tool results in this line that say a command went to the background (a real result, not a quote of one).
    private func launches(in line: Data, into state: inout Commands) {
        guard let d = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              d["type"] as? String == "user",
              let content = (d["message"] as? [String: Any])?["content"] as? [[String: Any]] else { return }
        let at = (d["timestamp"] as? String).flatMap { isoDate.date(from: $0) } ?? Date()
        let prefix = "Command running in background with ID: "
        for block in content where block["type"] as? String == "tool_result" {
            let texts: [String] = (block["content"] as? String).map { [$0] }
                ?? (block["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
            for text in texts where text.hasPrefix(prefix) {
                let id = String(text.dropFirst(prefix.count).prefix { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" })
                var output: String?
                if let r = text.range(of: "Output is being written to: ") {
                    output = String(text[r.upperBound...].prefix { !$0.isWhitespace })
                    if output?.hasSuffix(".") == true { output?.removeLast() }
                }
                if !id.isEmpty { state.running[id] = (at, output) }
            }
        }
    }

    /// The last `bytes` of a file, split into lines, newest first. The first, partial line is dropped.
    private func tailLines(_ file: URL, bytes: Int) -> [Data] {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return [] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        let length = min(size, UInt64(bytes))
        try? handle.seek(toOffset: size - length)
        guard let data = try? handle.read(upToCount: Int(length)) else { return [] }
        var lines = data.split(separator: 0x0A)
        if length < size, !lines.isEmpty { lines.removeFirst() }
        return lines.reversed().map { Data($0) }
    }

    /// Claude Code names a folder's transcript directory by replacing every character other than A–Z, a–z
    /// and 0–9 with "-".
    private static func folderName(_ path: String) -> String {
        var out = ""
        for scalar in path.unicodeScalars {
            if scalar.isASCII, CharacterSet.alphanumerics.contains(scalar) {
                out.unicodeScalars.append(scalar)
            } else {
                out += String(repeating: "-", count: String(scalar).utf16.count)
            }
        }
        return out
    }

    private func modifiedDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }
}
