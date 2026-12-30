import Foundation

public enum UploadState: Equatable, Sendable {
    case notCloud
    case waiting
    case uploaded
}

public protocol UploadChecking: Sendable {
    func state(of url: URL) -> UploadState
}

public struct FileProviderUploads: UploadChecking {
    public init() {}

    public func state(of url: URL) -> UploadState {
        var fresh = url
        fresh.removeAllCachedResourceValues()
        let values = try? fresh.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemIsUploadedKey])
        guard values?.isUbiquitousItem == true else { return .notCloud }
        return values?.ubiquitousItemIsUploaded == true ? .uploaded : .waiting
    }
}

public struct VaultStatus: Equatable, Sendable {
    public var waiting: Int
    public var missing: Int

    public init(waiting: Int = 0, missing: Int = 0) {
        self.waiting = waiting
        self.missing = missing
    }
}

public final class SafetyVault: @unchecked Sendable {
    struct Entry: Codable {
        let safetyPath: String
        let destination: Data
    }

    public let root: URL
    private let lock = NSLock()
    private let files = FileManager.default
    private var ledger: URL { root.appendingPathComponent("ledger.json") }

    public init(root: URL) {
        self.root = root
    }

    public static var standard: SafetyVault {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return SafetyVault(root: support.appendingPathComponent("Pocket Mover/Safety Copies"))
    }

    func openSession() throws -> URL {
        try lock.withLock {
            try files.createDirectory(at: root, withIntermediateDirectories: true)
            try discardUnrecorded()
            let session = root.appendingPathComponent(UUID().uuidString)
            try files.createDirectory(at: session, withIntermediateDirectories: false)
            return session
        }
    }

    func protect(_ copies: [(safety: URL, destination: URL)]) throws {
        try lock.withLock {
            let added = try copies.map { copy in
                Entry(
                    safetyPath: relativePath(of: copy.safety),
                    destination: try copy.destination.bookmarkData()
                )
            }
            try write(try entries() + added)
        }
    }

    @discardableResult
    public func release(using uploads: any UploadChecking, waitsForUpload: Bool = true) throws -> VaultStatus {
        try lock.withLock {
            var status = VaultStatus()
            var remaining: [Entry] = []
            let recorded = try entries()
            for entry in recorded {
                let safety = root.appendingPathComponent(entry.safetyPath)
                guard files.fileExists(atPath: safety.path) else { continue }
                guard let destination = locate(entry) else {
                    status.missing += 1
                    remaining.append(entry)
                    continue
                }
                if waitsForUpload, uploads.state(of: destination) == .waiting {
                    status.waiting += 1
                    remaining.append(entry)
                } else {
                    try files.removeItem(at: safety)
                    removeIfEmpty(safety.deletingLastPathComponent())
                }
            }
            if remaining.count != recorded.count { try write(remaining) }
            return status
        }
    }

    public func discardInterrupted() throws {
        try lock.withLock {
            guard files.fileExists(atPath: root.path) else { return }
            try discardUnrecorded()
        }
    }

    private func locate(_ entry: Entry) -> URL? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: entry.destination,
            options: [.withoutUI, .withoutMounting],
            bookmarkDataIsStale: &isStale
        ), files.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private func entries() throws -> [Entry] {
        guard files.fileExists(atPath: ledger.path) else { return [] }
        return try JSONDecoder().decode([Entry].self, from: Data(contentsOf: ledger))
    }

    private func write(_ entries: [Entry]) throws {
        try JSONEncoder().encode(entries).write(to: ledger, options: .atomic)
    }

    private func discardUnrecorded() throws {
        let recorded = Set(try entries().map(\.safetyPath))
        for session in try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            guard UUID(uuidString: session.lastPathComponent) != nil else { continue }
            for copy in try files.contentsOfDirectory(at: session, includingPropertiesForKeys: nil)
            where !recorded.contains(relativePath(of: copy)) {
                try files.removeItem(at: copy)
            }
            removeIfEmpty(session)
        }
    }

    private func relativePath(of copy: URL) -> String {
        copy.pathComponents.suffix(2).joined(separator: "/")
    }

    private func removeIfEmpty(_ directory: URL) {
        guard directory != root, (try? files.contentsOfDirectory(atPath: directory.path))?.isEmpty == true else { return }
        try? files.removeItem(at: directory)
    }
}
