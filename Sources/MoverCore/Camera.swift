import Darwin
import Foundation
import IOKit

public struct CameraVolume: Equatable, Sendable {
    public let device: String
    public let mountPoint: URL

    public init(device: String, mountPoint: URL) {
        self.device = device
        self.mountPoint = mountPoint
    }

    public var wholeDisk: String {
        guard let match = device.firstMatch(of: /^disk\d+/) else { return device }
        return String(match.output)
    }
}

public struct Camera: Equatable, Sendable {
    public let name: String
    public let model: CameraModel?
    public let volumes: [CameraVolume]

    public init(name: String, model: CameraModel? = nil, volumes: [CameraVolume]) {
        self.name = name
        self.model = model
        self.volumes = volumes
    }
}

public enum CameraFinder {
    static let djiVendorID = 0x2CA3

    public static func find() -> Camera? {
        var product: String?
        var volumes: [CameraVolume] = []
        for entry in MountTable.entries() {
            guard let usb = usbIdentity(ofDevice: entry.device), usb.vendor == djiVendorID else { continue }
            let mountPoint = URL(fileURLWithPath: entry.mountPoint)
            product = product ?? usb.product
            volumes.append(CameraVolume(device: entry.device, mountPoint: mountPoint))
        }
        guard !volumes.isEmpty else { return nil }
        let identity = identify(product: product, volumes: volumes.map(\.mountPoint.lastPathComponent))
        return Camera(name: identity.name ?? "camera", model: identity.model, volumes: volumes)
    }

    static func identify(product: String?, volumes: [String]) -> (name: String?, model: CameraModel?) {
        let model = ([product].compactMap { $0 } + volumes).lazy.compactMap(CameraModel.init(reportedName:)).first
        return (model?.name ?? volumes.first.flatMap { readableName(product: product, volume: $0) }, model)
    }

    static func readableName(product: String?, volume: String) -> String? {
        let source = volume.hasPrefix("Osmo") ? volume : product
        guard let model = source?.split(whereSeparator: { "-_: ".contains($0) }).first else { return nil }
        return String(model)
            .replacing(/([a-z])([A-Z])/) { "\($0.output.1) \($0.output.2)" }
            .replacing(/([a-z])(\d)/) { "\($0.output.1) \($0.output.2)" }
    }

    private static func usbIdentity(ofDevice device: String) -> (vendor: Int, product: String?)? {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, device) else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        let upwards = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        func property(_ key: String) -> CFTypeRef? {
            IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString, kCFAllocatorDefault, upwards)
        }
        guard let vendor = property("idVendor") as? Int else { return nil }
        return (vendor, property("USB Product Name") as? String)
    }
}

enum MountTable {
    struct Entry {
        let device: String
        let mountPoint: String
    }

    static func entries() -> [Entry] {
        let expected = getfsstat(nil, 0, MNT_NOWAIT)
        guard expected > 0 else { return [] }
        var table: [statfs] = Array(repeating: statfs(), count: Int(expected) + 8)
        let byteCount = Int32(table.count * MemoryLayout<statfs>.stride)
        let filled = getfsstat(&table, byteCount, MNT_NOWAIT)
        return table.prefix(Int(max(filled, 0))).compactMap { item in
            let source = text(item.f_mntfromname)
            guard source.hasPrefix("/dev/") else { return nil }
            return Entry(device: String(source.dropFirst(5)), mountPoint: text(item.f_mntonname))
        }
    }

    static func mountPoint(ofDevice device: String) -> URL? {
        entries().first { $0.device == device }.map { URL(fileURLWithPath: $0.mountPoint) }
    }

    private static func text<T>(_ field: T) -> String {
        withUnsafeBytes(of: field) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

public protocol VolumeControlling: Sendable {
    func remount(_ volume: CameraVolume) throws -> CameraVolume
    func eject(_ volume: CameraVolume) throws
    func isPresent(_ volume: CameraVolume) -> Bool
}

public struct DiskutilFailure: Error, Equatable {
    public let command: String
    public let output: String
}

public struct DiskutilVolumes: VolumeControlling {
    public init() {}

    public func remount(_ volume: CameraVolume) throws -> CameraVolume {
        try retrying { try diskutil("unmount", volume.device) }
        try retrying { try diskutil("mount", volume.device) }
        guard let mountPoint = MountTable.mountPoint(ofDevice: volume.device) else {
            throw DiskutilFailure(command: "mount", output: "")
        }
        return CameraVolume(device: volume.device, mountPoint: mountPoint)
    }

    public func eject(_ volume: CameraVolume) throws {
        guard isPresent(volume) else { return }
        try retrying { try diskutil("eject", volume.wholeDisk) }
    }

    public func isPresent(_ volume: CameraVolume) -> Bool {
        MountTable.mountPoint(ofDevice: volume.device) != nil
    }

    private func retrying(_ work: () throws -> Void) throws {
        for _ in 0..<4 {
            do { return try work() } catch { Thread.sleep(forTimeInterval: 1) }
        }
        try work()
    }

    private func diskutil(_ arguments: String...) throws {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw DiskutilFailure(command: arguments[0], output: text)
        }
    }
}
