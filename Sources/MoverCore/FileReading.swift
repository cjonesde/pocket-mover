import CryptoKit
import Darwin
import Foundation

public struct SystemFailure: Error, Equatable {
    public let operation: String
    public let item: String
    public let code: Int32
}

public protocol FileReading: Sendable {
    func read(_ url: URL, consume: (UnsafeRawBufferPointer) throws -> Void) throws
}

public struct SmallUncachedReader: FileReading {
    public static let blockSize = 64 * 1024

    public init() {}

    public func read(_ url: URL, consume: (UnsafeRawBufferPointer) throws -> Void) throws {
        let descriptor = open(url.path, O_RDONLY)
        guard descriptor >= 0 else {
            throw SystemFailure(operation: "open", item: url.lastPathComponent, code: errno)
        }
        defer { close(descriptor) }
        guard fcntl(descriptor, F_NOCACHE, 1) != -1 else {
            throw SystemFailure(operation: "bypass cache", item: url.lastPathComponent, code: errno)
        }
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: Self.blockSize, alignment: 16 * 1024)
        defer { buffer.deallocate() }
        while true {
            let count = Darwin.read(descriptor, buffer.baseAddress, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                throw SystemFailure(operation: "read", item: url.lastPathComponent, code: errno)
            }
            if count == 0 { return }
            try consume(UnsafeRawBufferPointer(rebasing: buffer[0..<count]))
        }
    }
}

public struct Fingerprint: Equatable, Sendable {
    public let digest: Data
    public let size: Int64

    public static func of(
        _ url: URL,
        reader: any FileReading,
        onBytes: (Int) throws -> Void = { _ in }
    ) throws -> Fingerprint {
        var hasher = SHA256()
        var size: Int64 = 0
        try reader.read(url) { bytes in
            hasher.update(bufferPointer: bytes)
            size += Int64(bytes.count)
            try onBytes(bytes.count)
        }
        return Fingerprint(digest: Data(hasher.finalize()), size: size)
    }
}

struct FileFacts: Equatable, Sendable {
    let size: Int64
    let modifiedSeconds: Int
    let modifiedNanoseconds: Int

    init(of url: URL) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            throw SystemFailure(operation: "inspect", item: url.lastPathComponent, code: errno)
        }
        size = Int64(info.st_size)
        modifiedSeconds = info.st_mtimespec.tv_sec
        modifiedNanoseconds = info.st_mtimespec.tv_nsec
    }
}
