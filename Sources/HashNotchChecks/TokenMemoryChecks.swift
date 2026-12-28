import Darwin
import FeatureTokens
import Foundation

/// What counting tokens costs while it is happening.
@MainActor
func tokenMemoryChecks() {
    /// The memory this program is holding on to.
    ///
    /// Not its size as macOS counts it: that includes memory already let go and
    /// not yet taken back, which on a busy machine is most of the difference.
    func held() -> Int64 {
        var statistics = malloc_statistics_t()
        malloc_zone_statistics(nil, &statistics)
        return Int64(statistics.size_in_use)
    }

    let megabyte = 1 << 20
    let log = FileManager.default.temporaryDirectory
        .appendingPathComponent("hashnotch-check-\(UUID().uuidString).jsonl")
    defer { try? FileManager.default.removeItem(at: log) }
    let line = "{\"note\":\"" + String(repeating: "x", count: 1_011) + "\"}\n"
    let block = Data(String(repeating: line, count: megabyte / line.utf8.count).utf8)
    FileManager.default.createFile(atPath: log.path, contents: nil)
    guard let writer = try? FileHandle(forWritingTo: log) else {
        check("a large log can be written to be read back", false)
        return
    }
    for _ in 0..<96 { autoreleasepool { writer.write(block) } }
    let record = "{\"ts\":\"2026-01-02T03:04:05.000Z\",\"input_tokens\":7,\"output_tokens\":5}\n"
    writer.write(Data(record.utf8))
    try? writer.close()

    // Measured before the outer pool drains, which is where a count on a
    // background queue stands until the whole of it has finished.
    let (grew, counted): (Int64, Int64) = autoreleasepool {
        let before = held()
        let total = TokenUsageReader.tokens(inEcosystemFile: log, since: Date(timeIntervalSince1970: 0))
        return (held() - before, total.io)
    }
    check("a large log is read to its very end", counted == 12)
    check("and is never held in memory whole", grew < Int64(24 * megabyte))
}
