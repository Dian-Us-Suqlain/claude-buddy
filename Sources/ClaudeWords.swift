import Foundation

// MARK: - Claude Code's own words (the spinner's "Actioning…", the "Cooked for 1m 32s" line)

/// Claude Code keeps its word lists inside its own program. They're read from the installed copy
/// (once per Claude Code version, cached), so the mascot uses the same words as your Claude Code,
/// with your `spinnerVerbs` setting applied the way Claude Code applies it. If they can't be read,
/// the mascot's own words are used instead.
enum ClaudeWords {
    /// The words for "working", after your `spinnerVerbs`. Never empty.
    static var working: [String] { apply(custom(), to: extracted?.working ?? SpinnerVerbs.all) }
    /// The words for "done" ("Baked", "Brewed", …). Empty when they couldn't be read.
    static var done: [String] { extracted?.done ?? [] }
    /// Where the words came from, for the log and the checks.
    static var source: String {
        guard let e = extracted else { return "built-in: \(SpinnerVerbs.all.count) words" }
        return "\(e.source): \(e.working.count) words"
    }
    /// Called on the main thread when a (re)read changed the lists.
    static var onChange: (() -> Void)?

    private static var extracted: Lists?
    private static var busy = false
    static var home = FileManager.default.homeDirectoryForCurrentUser   // swappable for the checks

    struct Lists: Codable, Equatable {
        var working: [String]
        var done: [String]
        var source = ""
    }

    // MARK: Reading Claude Code

    /// Re-reads the lists in the background if the installed Claude Code changed (cheap otherwise).
    static func refresh() {
        guard !busy else { return }
        busy = true
        DispatchQueue.global(qos: .utility).async {
            let found = load()
            DispatchQueue.main.async {
                busy = false
                guard found != extracted else { return }
                extracted = found
                NSLog("Claude Buddy: words from %@", source)
                onChange?()
            }
        }
    }

    /// The first Claude Code program whose lists can be read: from the cache if it hasn't changed.
    private static func load() -> Lists? {
        let fm = FileManager.default
        let cacheURL = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.dianussuqlain.claudebuddy/claude-words.json")
        struct Cache: Codable { var path: String; var size: Int; var modified: Double; var lists: Lists }
        let cached = (try? Data(contentsOf: cacheURL)).flatMap { try? JSONDecoder().decode(Cache.self, from: $0) }

        for url in candidates() {
            guard let a = try? fm.attributesOfItem(atPath: url.path),
                  let size = (a[.size] as? NSNumber)?.intValue,
                  let modified = (a[.modificationDate] as? Date)?.timeIntervalSince1970 else { continue }
            if let c = cached, c.path == url.path, c.size == size, c.modified == modified { return c.lists }
            guard var lists = extract(from: url) else { continue }
            lists.source = "Claude Code " + (version(in: url.path) ?? url.lastPathComponent)
            try? fm.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(Cache(path: url.path, size: size, modified: modified, lists: lists)) {
                try? data.write(to: cacheURL, options: .atomic)
            }
            return lists
        }
        return nil
    }

    /// The `claude` command outside the home folder (Homebrew, npm). Swappable for the checks.
    static var systemBins = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]

    /// Where Claude Code may be installed, most likely first: the native install, the `claude`
    /// command (Homebrew, npm: resolves to the program or its cli.js), then the Claude app's own copy.
    /// `home` is passed in by Setup's checks, so they never swap the shared one that `load()` reads in the background.
    static func candidates(home: URL = home) -> [URL] {
        let fm = FileManager.default
        var out: [URL] = []
        func newest(in dir: URL) -> URL? {
            let names = (try? fm.contentsOfDirectory(atPath: dir.path))?.filter { version(in: $0) == $0 } ?? []
            return names.max(by: versionLess).map { dir.appendingPathComponent($0) }
        }
        if let v = newest(in: home.appendingPathComponent(".local/share/claude/versions")) { out.append(v) }
        for p in [home.appendingPathComponent(".local/bin/claude").path] + systemBins
        where fm.fileExists(atPath: p) {
            out.append(URL(fileURLWithPath: p).resolvingSymlinksInPath())
        }
        // ~/Library/Application Support/Claude/claude-code/<version>/<id>/claude.app/Contents/MacOS/claude
        if let v = newest(in: home.appendingPathComponent("Library/Application Support/Claude/claude-code")) {
            for id in (try? fm.contentsOfDirectory(atPath: v.path)) ?? [] {
                out.append(v.appendingPathComponent("\(id)/claude.app/Contents/MacOS/claude"))
            }
        }
        var seen = Set<String>()
        return out.filter { fm.isReadableFile(atPath: $0.path) && seen.insert($0.path).inserted }
    }

    private static let workingMarker = Data(#"["Accomplishing","Actioning","#.utf8)
    private static let doneMarker = Data(#"["Baked","Brewed","#.utf8)

    /// Finds both word arrays in Claude Code's program (about 200 MB, read in 8 MB pieces).
    static func extract(from url: URL, chunk: Int = 8 << 20) -> Lists? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        // Overlap: a marker cut in two is found in the next piece. Kept under half a piece so reading always moves on
        // (an overlap as big as the piece would re-read the same bytes forever).
        let overlap = min(4096, chunk / 2)
        guard overlap > max(workingMarker.count, doneMarker.count) else { return nil }
        var offset: UInt64 = 0
        var workingAt: UInt64?, doneAt: UInt64?
        while workingAt == nil || doneAt == nil {
            let more: Bool = autoreleasepool {   // frees each 8 MB piece before the next is read
                guard (try? fh.seek(toOffset: offset)) != nil,
                      let data = try? fh.read(upToCount: chunk), !data.isEmpty else { return false }
                if workingAt == nil, let r = data.range(of: workingMarker) { workingAt = offset + UInt64(r.lowerBound - data.startIndex) }
                if doneAt == nil, let r = data.range(of: doneMarker) { doneAt = offset + UInt64(r.lowerBound - data.startIndex) }
                return data.count == chunk
            }
            if !more { break }
            offset += UInt64(chunk - overlap)
        }
        func list(at pos: UInt64) -> [String]? {
            guard (try? fh.seek(toOffset: pos)) != nil, let data = try? fh.read(upToCount: 64 << 10) else { return nil }
            return parseArray(data)
        }
        guard let w = workingAt.flatMap(list), valid(w, atLeast: 20) else { return nil }
        let d = doneAt.flatMap(list).flatMap { valid($0, atLeast: 4) ? $0 : nil } ?? []
        return Lists(working: w, done: d)
    }

    /// A JavaScript array of string literals: `["a","b\xE9",…]`. nil if it isn't one.
    static func parseArray(_ data: Data) -> [String]? {
        let b = [UInt8](data)
        var i = 0, out: [String] = []
        func hex(_ n: Int) -> UInt32? {
            guard i + n <= b.count, let s = String(bytes: b[i..<i + n], encoding: .ascii), let v = UInt32(s, radix: 16) else { return nil }
            i += n
            return v
        }
        guard b.first == UInt8(ascii: "[") else { return nil }
        i = 1
        while i < b.count {
            guard b[i] == UInt8(ascii: "\"") else { return nil }
            i += 1
            var bytes: [UInt8] = []
            while true {
                guard i < b.count else { return nil }
                let c = b[i]; i += 1
                if c == UInt8(ascii: "\"") { break }
                guard c == UInt8(ascii: "\\") else { bytes.append(c); continue }
                guard i < b.count else { return nil }
                let e = b[i]; i += 1
                var scalar: UInt32?
                switch e {
                case UInt8(ascii: "x"): scalar = hex(2)
                case UInt8(ascii: "u"): scalar = hex(4)
                case UInt8(ascii: "'"), UInt8(ascii: "\""), UInt8(ascii: "\\"): scalar = UInt32(e)
                default: return nil
                }
                guard let v = scalar, let u = Unicode.Scalar(v) else { return nil }
                bytes.append(contentsOf: Array(String(Character(u)).utf8))
            }
            guard let s = String(bytes: bytes, encoding: .utf8) else { return nil }
            out.append(s)
            guard i < b.count else { return nil }
            if b[i] == UInt8(ascii: "]") { return out }
            guard b[i] == UInt8(ascii: ",") else { return nil }
            i += 1
        }
        return nil
    }

    /// Short words of letters only (plus ' - and spaces): anything else means Claude Code's format changed.
    static func valid(_ words: [String], atLeast n: Int) -> Bool {
        let allowed = CharacterSet.letters.union(CharacterSet(charactersIn: "'- "))
        return words.count >= n && words.allSatisfy {
            (1...30).contains($0.count) && $0.unicodeScalars.allSatisfy(allowed.contains)
        }
    }

    static func version(in path: String) -> String? {
        path.split(separator: "/").map(String.init).last { $0.split(separator: ".").count == 3 && $0.split(separator: ".").allSatisfy { Int($0) != nil } }
    }

    /// 2.1.99 < 2.1.332 < 2.10.0
    static func versionLess(_ a: String, _ b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        return x.lexicographicallyPrecedes(y)
    }

    // MARK: Your spinnerVerbs (in ~/.claude/settings.json)

    struct Custom: Equatable { var replace: Bool; var verbs: [String] }

    /// Claude Code's rule: "replace" uses only yours (unless you gave none), "append" adds yours.
    static func apply(_ c: Custom?, to base: [String]) -> [String] {
        guard let c else { return base }
        if c.replace { return c.verbs.isEmpty ? base : c.verbs }
        return base + c.verbs
    }

    /// The setting, as Claude Code reads it: `{ "mode": "append" | "replace", "verbs": [...] }`.
    static func parseCustom(_ settings: Data) -> Custom? {
        guard let obj = try? JSONSerialization.jsonObject(with: settings) as? [String: Any],
              let sv = obj["spinnerVerbs"] as? [String: Any],
              let mode = sv["mode"] as? String, mode == "append" || mode == "replace",
              let verbs = sv["verbs"] as? [String] else { return nil }
        return Custom(replace: mode == "replace", verbs: verbs)
    }

    private static var customCache: (checked: Double, modified: Date?, value: Custom?) = (-1e9, nil, nil)
    private static func custom() -> Custom? {
        let now = Date().timeIntervalSince1970
        guard now - customCache.checked > 2 else { return customCache.value }   // looked at every 2 s at most
        let url = home.appendingPathComponent(".claude/settings.json")
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        if modified != customCache.modified {
            customCache.value = (try? Data(contentsOf: url)).flatMap(parseCustom)
        }
        customCache.checked = now
        customCache.modified = modified
        return customCache.value
    }

    // MARK: "Cooked for 1m 32s"

    /// The same word Claude Code picks for a finished turn: a hash of its turn_duration line's uuid.
    static func doneWord(forUUID uuid: String) -> String? {
        let list = done
        guard !list.isEmpty else { return nil }
        return list[doneIndex(uuid, count: list.count)]
    }

    /// Claude Code: `h = (h << 5) - h + charCode | 0` over the uuid, then `(h >>> 0) % count`.
    static func doneIndex(_ uuid: String, count: Int) -> Int {
        var h: Int32 = 0
        for u in uuid.utf16 { h = (h &<< 5) &- h &+ Int32(u) }
        return Int(UInt32(bitPattern: h) % UInt32(count))
    }

    /// A duration written the way Claude Code writes it in that line: "12s", "1m 32s", "1h 4m 0s", "1d 2h 3m".
    static func duration(ms: Int) -> String {
        if ms < 60_000 { return ms <= 0 ? "0s" : "\(ms / 1000)s" }
        var d = ms / 86_400_000, h = ms % 86_400_000 / 3_600_000, m = ms % 3_600_000 / 60_000
        var s = Int((Double(ms % 60_000) / 1000).rounded())
        if s == 60 { s = 0; m += 1 }
        if m == 60 { m = 0; h += 1 }
        if h == 24 { h = 0; d += 1 }
        if d > 0 { return "\(d)d \(h)h \(m)m" }
        if h > 0 { return "\(h)h \(m)m \(s)s" }
        return "\(m)m \(s)s"
    }

    // MARK: The to-do in progress

    /// What Claude Code shows instead of the word while a to-do is in progress: the first item that is
    /// neither pending nor completed, by its activeForm, else its subject. `nil`: none in progress.
    /// `known` is false when the session has no task folder (older Claude Code: see the transcript).
    static func activeTask(session id: String) -> (known: Bool, text: String?) {
        let dir = home.appendingPathComponent(".claude/tasks/\(id)")
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return (false, nil) }
        let items: [[String: Any]] = files.filter { $0.hasSuffix(".json") }
            .sorted { (Int($0.dropLast(5)) ?? .max, $0) < (Int($1.dropLast(5)) ?? .max, $1) }
            .compactMap { (try? Data(contentsOf: dir.appendingPathComponent($0))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
        return (true, inProgress(items, subjectKey: "subject"))
    }

    /// The rule above, for task files ("subject") and for older TodoWrite lists ("content").
    static func inProgress(_ items: [[String: Any]], subjectKey: String) -> String? {
        guard let item = items.first(where: { let s = $0["status"] as? String; return s != "pending" && s != "completed" }) else { return nil }
        return [item["activeForm"], item[subjectKey]].lazy
            .compactMap { ($0 as? String)?.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .first { !$0.isEmpty }
    }
}
