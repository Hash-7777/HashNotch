import Darwin
import FeatureTokens
import Foundation

/// What counting tokens costs while it is happening.
@MainActor
func tokenMemoryChecks() {
    /// The figure Activity Monitor gives as this program's memory.
    func footprint() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int64(info.phys_footprint) : 0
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
        let before = footprint()
        let total = TokenUsageReader.tokens(inEcosystemFile: log, since: Date(timeIntervalSince1970: 0))
        return (footprint() - before, total.io)
    }
    check("a large log is read to its very end", counted == 12)
    check("and is never held in memory whole", grew < Int64(24 * megabyte))
}
