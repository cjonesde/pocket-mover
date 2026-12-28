import Foundation
import Testing
@testable import MoverCore

@Suite(.enabled(if: ProcessInfo.processInfo.environment["POCKET_MOVER_DISK_TESTS"] != nil))
struct DiskImageTests {
    @Test func movesFromARealExFATDiskAndEjectsIt() throws {
        let bench = try Bench()
        let image = bench.root.appendingPathComponent("camera.dmg")
        try shell("/usr/bin/hdiutil", "create", "-size", "200m", "-fs", "ExFAT", "-volname", "PMTEST", image.path)
        try shell("/usr/bin/hdiutil", "attach", "-nobrowse", image.path)
        let entry = try #require(MountTable.entries().first { $0.mountPoint.hasPrefix("/Volumes/PMTEST") })
        let volume = CameraVolume(device: entry.device, mountPoint: URL(fileURLWithPath: entry.mountPoint))
        let control = DiskutilVolumes()
        defer { try? control.eject(volume) }

        let media = volume.mountPoint.appendingPathComponent("DCIM/DJI_001")
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        let video = Data((0..<60_000_000).map { UInt8(truncatingIfNeeded: $0 &* 131 >> 3) })
        let recorded = Date(timeIntervalSince1970: 1_790_000_000)
        for name in ["A.MP4", "B.MP4"] {
            let file = media.appendingPathComponent(name)
            try video.write(to: file)
            try FileManager.default.setAttributes([.modificationDate: recorded], ofItemAtPath: file.path)
        }

        func engine() -> MoveEngine {
            MoveEngine(
                camera: Camera(name: "Pocket", volumes: [volume]),
                destination: bench.inbox,
                vault: bench.vault,
                uploads: bench.uploads
            )
        }

        let result = try engine().run()
        #expect(result.moved.count == 2 && result.leftOnCamera.isEmpty && result.ejected)
        #expect(!control.isPresent(volume))
        for name in ["A.MP4", "B.MP4"] {
            let placed = bench.inbox.appendingPathComponent(name)
            #expect(try Data(contentsOf: placed) == video)
            let modified = try FileManager.default.attributesOfItem(atPath: placed.path)[.modificationDate] as? Date
            #expect(modified == recorded)
        }

        try shell("/usr/bin/hdiutil", "attach", "-nobrowse", image.path)
        let again = try #require(MountTable.entries().first { $0.mountPoint.hasPrefix("/Volumes/PMTEST") })
        let left = try FileManager.default.contentsOfDirectory(atPath: again.mountPoint + "/DCIM/DJI_001")
        #expect(left.filter { $0.hasSuffix(".MP4") }.isEmpty)
        try shell("/usr/bin/hdiutil", "detach", "/dev/" + again.device)
    }

    private func shell(_ tool: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
    }
}
