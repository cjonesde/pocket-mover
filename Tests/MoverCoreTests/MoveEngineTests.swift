import Foundation
import Testing
@testable import MoverCore

final class Bench {
    let root: URL
    let cameraRoot: URL
    let inbox: URL
    let vault: SafetyVault
    let control = FolderVolumes()
    let uploads = ManualUploads()
    let reader = FaultyReader()

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("pocket-mover-\(UUID().uuidString)")
        cameraRoot = root.appendingPathComponent("camera")
        inbox = root.appendingPathComponent("inbox")
        vault = SafetyVault(root: root.appendingPathComponent("vault"))
        let media = cameraRoot.appendingPathComponent("DCIM/DJI_001")
        try FileManager.default.createDirectory(at: media, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    func original(_ name: String) -> URL { cameraRoot.appendingPathComponent("DCIM/DJI_001/\(name)") }

    @discardableResult
    func record(_ name: String, seed: UInt8 = 7, size: Int = 300_000) throws -> Data {
        let data = Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 13) ^ seed })
        try data.write(to: original(name))
        return data
    }

    func engine() -> MoveEngine {
        MoveEngine(
            camera: Camera(name: "Pocket", volumes: [CameraVolume(device: "disk99s1", mountPoint: cameraRoot)]),
            destination: inbox,
            vault: vault,
            cameraReader: reader,
            control: control,
            uploads: uploads
        )
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    var safetyCopies: Int {
        let items = FileManager.default.enumerator(at: vault.root, includingPropertiesForKeys: [.isRegularFileKey])
        return items?.compactMap { $0 as? URL }.filter {
            $0.lastPathComponent != "ledger.json"
                && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }.count ?? 0
    }
}

final class FolderVolumes: VolumeControlling, @unchecked Sendable {
    var remounts = 0
    var ejects = 0
    var isBusy = false
    var isConnected = true

    func remount(_ volume: CameraVolume) throws -> CameraVolume {
        if isBusy { throw DiskutilFailure(command: "unmount", output: "busy") }
        remounts += 1
        return volume
    }

    func eject(_ volume: CameraVolume) throws { ejects += 1 }
    func isPresent(_ volume: CameraVolume) -> Bool { isConnected }
}

final class ManualUploads: UploadChecking, @unchecked Sendable {
    var current = UploadState.notCloud
    func state(of url: URL) -> UploadState { current }
}

final class FaultyReader: FileReading, @unchecked Sendable {
    var damagedReads: (String, Int) -> Bool = { _, _ in false }
    var afterRead: (String, Int) -> Void = { _, _ in }
    private var reads: [String: Int] = [:]

    func read(_ url: URL, consume: (UnsafeRawBufferPointer) throws -> Void) throws {
        let name = url.lastPathComponent
        let number = reads[name, default: 0] + 1
        reads[name] = number
        var isFirstBlock = true
        try SmallUncachedReader().read(url) { bytes in
            guard isFirstBlock, damagedReads(name, number) else { return try consume(bytes) }
            isFirstBlock = false
            var damaged = [UInt8](bytes)
            for index in 256..<384 { damaged[index] ^= UInt8(truncatingIfNeeded: number) | 0x80 }
            try damaged.withUnsafeBytes(consume)
        }
        afterRead(name, number)
    }
}

@Suite struct MoveEngineTests {
    @Test func movesCleanFilesThenEjects() throws {
        let bench = try Bench()
        let video = try bench.record("A.MP4")
        let photo = try bench.record("B.JPG", seed: 9)
        let result = try bench.engine().run()
        #expect(result.leftOnCamera.isEmpty && result.ejected && !result.originalsKept)
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("A.MP4")) == video)
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("B.JPG")) == photo)
        #expect(!bench.exists(bench.original("A.MP4")) && !bench.exists(bench.original("B.JPG")))
        #expect(bench.control.remounts == 1 && bench.control.ejects == 1)
        #expect(bench.safetyCopies == 0)
    }

    @Test func retriesWhenTheFirstReadIsDamaged() throws {
        let bench = try Bench()
        let video = try bench.record("A.MP4")
        bench.reader.damagedReads = { _, number in number == 1 }
        let result = try bench.engine().run()
        #expect(result.leftOnCamera.isEmpty)
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("A.MP4")) == video)
        #expect(bench.control.remounts == 2)
    }

    @Test func leavesAFileOnTheCameraWhenEveryReadIsDamaged() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        let good = try bench.record("B.MP4", seed: 3)
        bench.reader.damagedReads = { name, _ in name == "A.MP4" }
        let result = try bench.engine().run()
        #expect(result.leftOnCamera == ["A.MP4"] && !result.ejected)
        #expect(bench.exists(bench.original("A.MP4")))
        #expect(!bench.exists(bench.inbox.appendingPathComponent("A.MP4")))
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("B.MP4")) == good)
        #expect(!bench.exists(bench.original("B.MP4")))
        #expect(bench.control.ejects == 0)
    }

    @Test func keepsOriginalsWhenAsked() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.uploads.current = .waiting
        let result = try bench.engine().run(keepOriginals: { true })
        #expect(result.originalsKept && result.ejected)
        #expect(bench.exists(bench.original("A.MP4")) && bench.exists(bench.inbox.appendingPathComponent("A.MP4")))
        #expect(bench.safetyCopies == 0)
    }

    @Test func recognisesAFileThatIsAlreadyInASubfolder() throws {
        let bench = try Bench()
        let video = try bench.record("A.MP4")
        let sorted = bench.inbox.appendingPathComponent("earlier")
        try FileManager.default.createDirectory(at: sorted, withIntermediateDirectories: true)
        try video.write(to: sorted.appendingPathComponent("A.MP4"))
        let result = try bench.engine().run()
        #expect(result.moved.map(\.lastPathComponent) == ["A.MP4"] && result.leftOnCamera.isEmpty)
        #expect(!bench.exists(bench.inbox.appendingPathComponent("A.MP4")))
        #expect(!bench.exists(bench.original("A.MP4")))
    }

    @Test func neverOverwritesADifferentFileWithTheSameName() throws {
        let bench = try Bench()
        let video = try bench.record("A.MP4")
        let other = Data(repeating: 1, count: video.count)
        try other.write(to: bench.inbox.appendingPathComponent("A.MP4"))
        _ = try bench.engine().run()
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("A.MP4")) == other)
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("A 2.MP4")) == video)
    }

    @Test func stoppingLeavesEverythingOnTheCamera() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        try bench.record("B.MP4")
        var blocks = 0
        #expect(throws: MoveFailure.stopped) {
            try bench.engine().run(isStopped: { blocks += 1; return blocks > 7 })
        }
        #expect(bench.exists(bench.original("A.MP4")) && bench.exists(bench.original("B.MP4")))
        #expect(try FileManager.default.contentsOfDirectory(atPath: bench.inbox.path).isEmpty)
        #expect(bench.safetyCopies == 0)
    }

    @Test func refusesToRemoveWhenTheCacheCannotBeCleared() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.control.isBusy = true
        #expect(throws: MoveFailure.cameraBusy) { try bench.engine().run() }
        #expect(bench.exists(bench.original("A.MP4")))
    }

    @Test func reportsADisconnectedCamera() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.reader.afterRead = { [control = bench.control] _, _ in control.isConnected = false; control.isBusy = true }
        #expect(throws: MoveFailure.cameraDisconnected) { try bench.engine().run() }
        #expect(bench.exists(bench.original("A.MP4")))
    }

    @Test func keepsAnOriginalThatChangedAfterItWasChecked() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        let original = bench.original("A.MP4")
        bench.reader.afterRead = { _, number in
            if number == 2 { try? Data("new recording".utf8).write(to: original) }
        }
        let result = try bench.engine().run()
        #expect(result.leftOnCamera == ["A.MP4"])
        #expect(try Data(contentsOf: original) == Data("new recording".utf8))
    }

    @Test func ejectsACameraWithoutFiles() throws {
        let bench = try Bench()
        let result = try bench.engine().run()
        #expect(result.moved.isEmpty && result.ejected)
    }

    @Test func failsWhenTheFolderIsGone() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        try FileManager.default.removeItem(at: bench.inbox)
        #expect(throws: MoveFailure.folderMissing) { try bench.engine().run() }
        #expect(bench.exists(bench.original("A.MP4")))
    }
}

@Suite struct SafetyVaultTests {
    @Test func holdsACopyUntilTheUploadIsDone() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.uploads.current = .waiting
        _ = try bench.engine().run()
        #expect(bench.safetyCopies == 1)
        #expect(try bench.vault.release(using: bench.uploads) == VaultStatus(waiting: 1))
        bench.uploads.current = .uploaded
        #expect(try bench.vault.release(using: bench.uploads) == VaultStatus())
        #expect(bench.safetyCopies == 0)
    }

    @Test func followsAFileThatWasRenamedAndSorted() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.uploads.current = .waiting
        _ = try bench.engine().run()
        let sorted = bench.root.appendingPathComponent("sorted.MP4")
        try FileManager.default.moveItem(at: bench.inbox.appendingPathComponent("A.MP4"), to: sorted)
        #expect(try bench.vault.release(using: bench.uploads) == VaultStatus(waiting: 1))
    }

    @Test func keepsTheCopyWhenTheCloudLosesTheFile() throws {
        let bench = try Bench()
        let video = try bench.record("A.MP4")
        bench.uploads.current = .waiting
        _ = try bench.engine().run()
        try FileManager.default.removeItem(at: bench.inbox.appendingPathComponent("A.MP4"))
        bench.uploads.current = .uploaded
        #expect(try bench.vault.release(using: bench.uploads) == VaultStatus(missing: 1))
        try bench.record("B.MP4")
        _ = try bench.engine().run()
        let copies = FileManager.default.enumerator(at: bench.vault.root, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.lastPathComponent.hasSuffix("A.MP4") }
        #expect(try copies.map { try Data(contentsOf: $0) } == [video])
    }

    @Test func leavesNoCopyBehindWhenCopiesAreTurnedOff() throws {
        let bench = try Bench()
        let video = try bench.record("A.MP4")
        bench.uploads.current = .waiting
        let result = try bench.engine().run(keepSafetyCopies: { false })
        #expect(result.isComplete)
        #expect(bench.safetyCopies == 0)
        #expect(!bench.exists(bench.original("A.MP4")))
        #expect(try Data(contentsOf: bench.inbox.appendingPathComponent("A.MP4")) == video)
    }

    @Test func removesWaitingCopiesOnceTheyAreTurnedOff() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.uploads.current = .waiting
        _ = try bench.engine().run()
        #expect(try bench.vault.release(using: bench.uploads, waitsForUpload: false) == VaultStatus())
        #expect(bench.safetyCopies == 0)
        #expect(bench.exists(bench.inbox.appendingPathComponent("A.MP4")))
    }

    @Test func keepsTheLastCopyOfALostFileEvenWhenTurnedOff() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.uploads.current = .waiting
        _ = try bench.engine().run()
        try FileManager.default.removeItem(at: bench.inbox.appendingPathComponent("A.MP4"))
        #expect(try bench.vault.release(using: bench.uploads, waitsForUpload: false) == VaultStatus(missing: 1))
        #expect(bench.safetyCopies == 1)
    }

    @Test func discardsOnlyTheCopiesOfAnInterruptedMove() throws {
        let bench = try Bench()
        try bench.record("A.MP4")
        bench.uploads.current = .waiting
        _ = try bench.engine().run()
        let interrupted = try bench.vault.openSession()
        try Data([1]).write(to: interrupted.appendingPathComponent("0-0-B.MP4"))
        #expect(bench.safetyCopies == 2)
        try bench.vault.discardInterrupted()
        #expect(bench.safetyCopies == 1)
        #expect(!bench.exists(interrupted))
        #expect(try bench.vault.release(using: bench.uploads) == VaultStatus(waiting: 1))
    }

    @Test func hasNothingToDiscardBeforeTheFirstMove() throws {
        try Bench().vault.discardInterrupted()
    }
}

@Suite struct CameraNameTests {
    @Test func dropsTheSerialNumberAndAddsSpaces() {
        #expect(CameraFinder.readableName(product: "OsmoPocket4P-ABC123", volume: "Pocket4P") == "Osmo Pocket 4P")
        #expect(CameraFinder.readableName(product: "OsmoWear_SN:ABC123", volume: "OsmoNano") == "Osmo Nano")
        #expect(CameraFinder.readableName(product: "OsmoWear_SN:ABC123", volume: "Untitled") == "Osmo Wear")
        #expect(CameraFinder.readableName(product: nil, volume: "Untitled") == nil)
        #expect(CameraVolume(device: "disk12s1", mountPoint: URL(fileURLWithPath: "/")).wholeDisk == "disk12")
    }
}
