import Darwin
import Foundation

public enum MoveStage: Int, CaseIterable, Comparable, Sendable {
    case copy
    case check
    case remove
    case eject

    public static func < (left: MoveStage, right: MoveStage) -> Bool { left.rawValue < right.rawValue }
}

public struct MoveProgress: Equatable, Sendable {
    public var stage: MoveStage
    public var fileCount: Int
    public var fraction: Double

    public init(stage: MoveStage, fileCount: Int, fraction: Double) {
        self.stage = stage
        self.fileCount = fileCount
        self.fraction = fraction
    }
}

public struct MoveResult: Equatable, Sendable {
    public var moved: [URL]
    public var leftOnCamera: [String]
    public var originalsKept: Bool
    public var ejected: Bool

    public init(moved: [URL], leftOnCamera: [String], originalsKept: Bool, ejected: Bool) {
        self.moved = moved
        self.leftOnCamera = leftOnCamera
        self.originalsKept = originalsKept
        self.ejected = ejected
    }

    public var isComplete: Bool { leftOnCamera.isEmpty && ejected }
}

public enum MoveFailure: Error, Equatable {
    case stopped
    case cameraDisconnected
    case cameraBusy
    case folderMissing
    case notEnoughSpace(missingBytes: Int64)
}

public final class MoveEngine {
    private struct SourceFile {
        let device: String
        let relativePath: String
        let facts: FileFacts
        var name: String { (relativePath as NSString).lastPathComponent }
    }

    private struct Candidate {
        let file: SourceFile
        let copy: URL
        let isAlreadyInFolder: Bool
    }

    private struct Checked {
        let candidate: Candidate
        let fingerprint: Fingerprint
    }

    private struct Placed {
        let file: SourceFile
        let destination: URL
    }

    private static let spareBytes: Int64 = 2_000_000_000
    private static let maximumRounds = 3

    private let destination: URL
    private let vault: SafetyVault
    private let cameraReader: any FileReading
    private let diskReader: any FileReading
    private let control: any VolumeControlling
    private let uploads: any UploadChecking
    private let files = FileManager.default

    private var volumes: [String: CameraVolume]
    private let volumeOrder: [String]
    private var bytesRead: Int64 = 0
    private var bytesExpected: Int64 = 1
    private var progress = MoveProgress(stage: .copy, fileCount: 0, fraction: 0)

    public init(
        camera: Camera,
        destination: URL,
        vault: SafetyVault,
        cameraReader: any FileReading = SmallUncachedReader(),
        diskReader: any FileReading = SmallUncachedReader(),
        control: any VolumeControlling = DiskutilVolumes(),
        uploads: any UploadChecking = FileProviderUploads()
    ) {
        self.destination = destination
        self.vault = vault
        self.cameraReader = cameraReader
        self.diskReader = diskReader
        self.control = control
        self.uploads = uploads
        volumes = Dictionary(uniqueKeysWithValues: camera.volumes.map { ($0.device, $0) })
        volumeOrder = camera.volumes.map(\.device)
    }

    public func run(
        keepOriginals: () -> Bool = { false },
        keepSafetyCopies: () -> Bool = { true },
        isStopped: () -> Bool = { false },
        report: (MoveProgress) -> Void = { _ in }
    ) throws -> MoveResult {
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: destination.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw MoveFailure.folderMissing
        }
        let found = try scan()
        progress.fileCount = found.count
        report(progress)
        guard !found.isEmpty else {
            return MoveResult(moved: [], leftOnCamera: [], originalsKept: false, ejected: ejectAll(report))
        }

        let session = try vault.openSession()
        var recorded = false
        defer { if !recorded { try? files.removeItem(at: session) } }

        let total = found.reduce(0) { $0 + $1.facts.size }
        try requireSpace(for: total, session: session)
        bytesExpected = max(total * 2, 1)

        var pending = found
        var checked: [Checked] = []
        let twins = indexOfDestination()
        for round in 0..<Self.maximumRounds where !pending.isEmpty {
            let candidates = try copyRound(pending, round: round, session: session, twins: twins, isStopped, report)
            try clearCameraCache(for: pending)
            let outcome = try checkRound(candidates, isStopped, report)
            checked += outcome.good
            pending = outcome.bad
            bytesExpected += pending.reduce(0) { $0 + $1.facts.size } * 2
        }

        guard !isStopped() else { throw MoveFailure.stopped }
        advance(to: .remove, report)
        let keeps = keepOriginals()
        var left = pending.map(\.name)
        var placed: [Placed] = []
        var safety: [(safety: URL, destination: URL)] = []
        for item in checked {
            do {
                let result = try place(item, session: session)
                placed.append(result.placed)
                safety.append((result.safety, result.placed.destination))
            } catch let failure as SystemFailure where failure.code == ENOSPC {
                throw MoveFailure.notEnoughSpace(missingBytes: item.fingerprint.size)
            } catch {
                left.append(item.candidate.file.name)
            }
        }
        if keeps {
            safety.forEach { try? files.removeItem(at: $0.safety) }
        } else {
            try vault.protect(safety)
            recorded = true
            for item in placed where !removeOriginal(item.file) { left.append(item.file.name) }
            _ = try? vault.release(using: uploads, waitsForUpload: keepSafetyCopies())
        }

        let ejected = left.isEmpty ? ejectAll(report) : false
        return MoveResult(
            moved: placed.map(\.destination),
            leftOnCamera: left,
            originalsKept: keeps,
            ejected: ejected
        )
    }

    private func scan() throws -> [SourceFile] {
        var found: [SourceFile] = []
        for device in volumeOrder {
            guard let volume = volumes[device], control.isPresent(volume) else { throw MoveFailure.cameraDisconnected }
            let media = volume.mountPoint.appendingPathComponent("DCIM")
            guard let paths = files.enumerator(atPath: media.path) else { continue }
            for case let path as String in paths where !(path as NSString).lastPathComponent.hasPrefix(".") {
                guard paths.fileAttributes?[.type] as? FileAttributeType == .typeRegular else { continue }
                let relativePath = "DCIM/" + path
                let facts = try FileFacts(of: volume.mountPoint.appendingPathComponent(relativePath))
                found.append(SourceFile(device: device, relativePath: relativePath, facts: facts))
            }
        }
        return found.sorted { ($0.name, $0.device) < ($1.name, $1.device) }
    }

    private func url(of file: SourceFile) throws -> URL {
        guard let volume = volumes[file.device] else { throw MoveFailure.cameraDisconnected }
        return volume.mountPoint.appendingPathComponent(file.relativePath)
    }

    private func requireSpace(for total: Int64, session: URL) throws {
        for folder in [session, destination] {
            let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            guard let free = values?.volumeAvailableCapacityForImportantUsage, free > 0 else { continue }
            let missing = total + Self.spareBytes - free
            if missing > 0 { throw MoveFailure.notEnoughSpace(missingBytes: missing) }
        }
    }

    private func indexOfDestination() -> [String: [URL]] {
        guard let items = files.enumerator(
            at: destination,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [:] }
        return Dictionary(grouping: items.compactMap { $0 as? URL }, by: \.lastPathComponent)
    }

    private func twin(of file: SourceFile, in index: [String: [URL]]) -> URL? {
        index[file.name]?.first { candidate in
            guard (try? FileFacts(of: candidate))?.size == file.facts.size else { return false }
            let status = try? candidate.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            return status?.ubiquitousItemDownloadingStatus.map { $0 == .current } ?? true
        }
    }

    private func copyRound(
        _ pending: [SourceFile],
        round: Int,
        session: URL,
        twins: [String: [URL]],
        _ isStopped: () -> Bool,
        _ report: (MoveProgress) -> Void
    ) throws -> [Candidate] {
        advance(to: .copy, report)
        var candidates: [Candidate] = []
        for (index, file) in pending.enumerated() {
            if round == 0, let twin = twin(of: file, in: twins) {
                candidates.append(Candidate(file: file, copy: twin, isAlreadyInFolder: true))
                try count(Int(file.facts.size), isStopped, report)
                continue
            }
            let target = session.appendingPathComponent("\(round)-\(index)-\(file.name)")
            candidates.append(Candidate(file: file, copy: target, isAlreadyInFolder: false))
            do {
                try copy(file, to: target, isStopped, report)
            } catch let failure as SystemFailure {
                if failure.code == ENOSPC { throw MoveFailure.notEnoughSpace(missingBytes: file.facts.size) }
                try requireCamera(file)
            }
        }
        return candidates
    }

    private func copy(
        _ file: SourceFile,
        to target: URL,
        _ isStopped: () -> Bool,
        _ report: (MoveProgress) -> Void
    ) throws {
        let descriptor = open(target.path, O_WRONLY | O_CREAT | O_EXCL, 0o644)
        guard descriptor >= 0 else { throw SystemFailure(operation: "create", item: file.name, code: errno) }
        defer { close(descriptor) }
        _ = fcntl(descriptor, F_NOCACHE, 1)
        try cameraReader.read(try url(of: file)) { bytes in
            var offset = 0
            while offset < bytes.count {
                let written = write(descriptor, bytes.baseAddress! + offset, bytes.count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    throw SystemFailure(operation: "write", item: file.name, code: errno)
                }
                offset += written
            }
            try count(bytes.count, isStopped, report)
        }
        let modified = timespec(tv_sec: file.facts.modifiedSeconds, tv_nsec: file.facts.modifiedNanoseconds)
        guard futimens(descriptor, [modified, modified]) == 0, fcntl(descriptor, F_FULLFSYNC) != -1 else {
            throw SystemFailure(operation: "save", item: file.name, code: errno)
        }
    }

    private func clearCameraCache(for pending: [SourceFile]) throws {
        for device in Set(pending.map(\.device)) {
            guard let volume = volumes[device] else { throw MoveFailure.cameraDisconnected }
            do {
                volumes[device] = try control.remount(volume)
            } catch {
                throw control.isPresent(volume) ? MoveFailure.cameraBusy : MoveFailure.cameraDisconnected
            }
        }
    }

    private func checkRound(
        _ candidates: [Candidate],
        _ isStopped: () -> Bool,
        _ report: (MoveProgress) -> Void
    ) throws -> (good: [Checked], bad: [SourceFile]) {
        advance(to: .check, report)
        var good: [Checked] = []
        var bad: [SourceFile] = []
        for candidate in candidates {
            if let fingerprint = try matchingFingerprint(candidate, isStopped, report) {
                good.append(Checked(candidate: candidate, fingerprint: fingerprint))
            } else {
                bad.append(candidate.file)
                if !candidate.isAlreadyInFolder { try? files.removeItem(at: candidate.copy) }
            }
        }
        return (good, bad)
    }

    private func matchingFingerprint(
        _ candidate: Candidate,
        _ isStopped: () -> Bool,
        _ report: (MoveProgress) -> Void
    ) throws -> Fingerprint? {
        let copied = Background { [diskReader] in try Fingerprint.of(candidate.copy, reader: diskReader) }
        let original: Fingerprint
        do {
            original = try Fingerprint.of(try url(of: candidate.file), reader: cameraReader) {
                try count($0, isStopped, report)
            }
        } catch is SystemFailure {
            try requireCamera(candidate.file)
            return nil
        }
        guard case .success(let copy) = copied.wait() else { return nil }
        return copy == original && original.size == candidate.file.facts.size ? original : nil
    }

    private func place(_ item: Checked, session: URL) throws -> (placed: Placed, safety: URL) {
        let candidate = item.candidate
        if candidate.isAlreadyInFolder {
            let safety = session.appendingPathComponent("twin-\(UUID().uuidString)-\(candidate.file.name)")
            try duplicate(candidate.copy, to: safety)
            try require(item.fingerprint, at: safety)
            return (Placed(file: candidate.file, destination: candidate.copy), safety)
        }
        let target = try placeWithoutOverwriting(candidate.copy, name: candidate.file.name)
        do {
            try require(item.fingerprint, at: target)
        } catch {
            try? files.removeItem(at: target)
            throw error
        }
        return (Placed(file: candidate.file, destination: target), candidate.copy)
    }

    private func placeWithoutOverwriting(_ source: URL, name: String) throws -> URL {
        let stem = (name as NSString).deletingPathExtension
        let suffix = (name as NSString).pathExtension
        for number in 1...999 {
            let numbered = number == 1 ? name : "\(stem) \(number)" + (suffix.isEmpty ? "" : ".\(suffix)")
            let target = destination.appendingPathComponent(numbered)
            do {
                try duplicate(source, to: target)
                return target
            } catch let failure as SystemFailure where failure.code == EEXIST {
                continue
            }
        }
        throw SystemFailure(operation: "name", item: name, code: EEXIST)
    }

    private func duplicate(_ source: URL, to target: URL) throws {
        if clonefile(source.path, target.path, 0) == 0 { return }
        if errno == EEXIST { throw SystemFailure(operation: "copy", item: target.lastPathComponent, code: EEXIST) }
        guard copyfile(source.path, target.path, nil, copyfile_flags_t(COPYFILE_ALL | COPYFILE_EXCL)) == 0 else {
            throw SystemFailure(operation: "copy", item: target.lastPathComponent, code: errno)
        }
    }

    private func require(_ fingerprint: Fingerprint, at url: URL) throws {
        guard try Fingerprint.of(url, reader: diskReader) == fingerprint else {
            throw SystemFailure(operation: "check", item: url.lastPathComponent, code: EIO)
        }
    }

    private func removeOriginal(_ file: SourceFile) -> Bool {
        guard let source = try? url(of: file), (try? FileFacts(of: source)) == file.facts else { return false }
        return unlink(source.path) == 0
    }

    private func ejectAll(_ report: (MoveProgress) -> Void) -> Bool {
        advance(to: .eject, report)
        var ejected = true
        for device in volumeOrder {
            guard let volume = volumes[device] else { continue }
            do { try control.eject(volume) } catch { ejected = false }
        }
        return ejected
    }

    private func requireCamera(_ file: SourceFile) throws {
        guard let volume = volumes[file.device], control.isPresent(volume) else {
            throw MoveFailure.cameraDisconnected
        }
    }

    private func advance(to stage: MoveStage, _ report: (MoveProgress) -> Void) {
        progress.stage = stage
        if stage >= .remove { progress.fraction = 1 }
        report(progress)
    }

    private func count(_ bytes: Int, _ isStopped: () -> Bool, _ report: (MoveProgress) -> Void) throws {
        if isStopped() { throw MoveFailure.stopped }
        bytesRead += Int64(bytes)
        progress.fraction = max(progress.fraction, min(Double(bytesRead) / Double(bytesExpected), 0.99))
        report(progress)
    }
}

private final class Background<Value: Sendable>: @unchecked Sendable {
    private let group = DispatchGroup()
    private var result: Result<Value, any Error>?

    init(_ work: @escaping @Sendable () throws -> Value) {
        DispatchQueue.global(qos: .userInitiated).async(group: group) {
            self.result = Result { try work() }
        }
    }

    func wait() -> Result<Value, any Error> {
        group.wait()
        return result!
    }
}
