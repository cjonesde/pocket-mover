import Foundation
import MoverCore
import Testing
@testable import MoverUI

@MainActor
@Suite struct LaunchTests {
    @Test func launchRemovesTheCopiesOfAnInterruptedMove() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pocket-mover-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let session = root.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: session, withIntermediateDirectories: true)
        try Data([1]).write(to: session.appendingPathComponent("0-0-A.MP4"))

        let model = MoverModel(vault: SafetyVault(root: root))
        let watching = Task { await model.watch() }
        defer { watching.cancel() }
        for _ in 0..<100 where FileManager.default.fileExists(atPath: session.path) {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!FileManager.default.fileExists(atPath: session.path))
    }
}
