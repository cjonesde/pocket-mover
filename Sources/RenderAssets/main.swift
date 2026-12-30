import AppKit
import MoverCore
import MoverUI
import SwiftUI

@MainActor
func savePNG(_ image: NSBitmapImageRep, to url: URL) throws {
    guard let data = image.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try data.write(to: url)
}

@MainActor
func renderIcon(to folder: URL) throws {
    let renderer = ImageRenderer(content: IconArt())
    renderer.scale = 1
    guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
    try savePNG(NSBitmapImageRep(cgImage: image), to: folder.appendingPathComponent("icon.png"))
}

@MainActor
func stage(_ model: MoverModel, dark: Bool) -> NSWindow {
    let view = NSHostingView(rootView: MoverView(model: model).background(Color(nsColor: .windowBackgroundColor)))
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 380), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    return window
}

@MainActor
func capture(_ window: NSWindow, as name: String, in folder: URL) throws {
    guard let view = window.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.fileWriteUnknown) }
    view.cacheDisplay(in: view.bounds, to: image)
    try savePNG(image, to: folder.appendingPathComponent("\(name).png"))
}

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
NSApplication.shared.setActivationPolicy(.prohibited)

let inbox = URL(fileURLWithPath: "/Users/me/Library/CloudStorage/GoogleDrive-me/My Drive/inbox")
let moved = (1...60).map { inbox.appendingPathComponent("\($0).MP4") }
func result(moved: [URL], left: [String] = [], kept: Bool = false, ejected: Bool = true) -> MoverModel.Screen {
    .finished(MoveResult(moved: moved, leftOnCamera: left, originalsKept: kept, ejected: ejected))
}

let pocket4P = CameraModel(.pocket, 4, variant: "P")
let nano = CameraModel(.nano)
let cameras: [(String, CameraModel?)] = [
    ("pocket", CameraModel(.pocket)),
    ("pocket-2", CameraModel(.pocket, 2)),
    ("pocket-3", CameraModel(.pocket, 3)),
    ("pocket-4", CameraModel(.pocket, 4)),
    ("pocket-4p", pocket4P),
    ("nano", nano),
    ("360", CameraModel(.panorama)),
    ("360-ii", CameraModel(.panorama, 2)),
    ("action", CameraModel(.action)),
    ("action-2", CameraModel(.action, 2)),
    ("action-3", CameraModel(.action, 3)),
    ("action-4", CameraModel(.action, 4)),
    ("action-5-pro", CameraModel(.action, 5, variant: "Pro")),
    ("action-6", CameraModel(.action, 6)),
    ("unknown", nil),
]

let screens: [(String, MoverModel)] = [
    ("folder", MoverModel(example: .needsFolder, folder: nil)),
    ("waiting", MoverModel(example: .waiting, folder: inbox)),
    ("moving", MoverModel(example: .moving(MoveProgress(stage: .check, fileCount: 60, fraction: 0.62)), folder: inbox, camera: pocket4P, timeLeft: "Less than a minute left")),
    ("moved", MoverModel(example: result(moved: moved), folder: inbox, camera: nano)),
    ("closing", MoverModel(example: result(moved: moved), folder: inbox, camera: nano, closesWhenDone: true, secondsUntilClose: 5)),
    ("uploading", MoverModel(example: result(moved: moved), folder: inbox, camera: pocket4P, safety: VaultStatus(waiting: 48))),
    ("kept", MoverModel(example: result(moved: moved, kept: true), folder: inbox, camera: pocket4P, keepsOriginals: true)),
    ("left", MoverModel(example: result(moved: moved, left: ["A", "B", "C"], ejected: false), folder: inbox, camera: pocket4P)),
    ("missing", MoverModel(example: .waiting, folder: inbox, safety: VaultStatus(missing: 2))),
    ("space", MoverModel(example: .failed(Problem(headline: "Not enough space on this Mac", detail: "Free up 12.4 GB. Nothing was removed.")), folder: inbox, camera: pocket4P)),
]

try renderIcon(to: output)
let moving = MoveProgress(stage: .check, fileCount: 60, fraction: 0.62)
let cameraScreens = cameras.map { name, camera in
    ("camera-\(name)", MoverModel(example: .moving(moving), folder: inbox, camera: camera))
}
let windows = (screens + cameraScreens).flatMap { name, model in
    [(name, stage(model, dark: false)), ("\(name)-dark", stage(model, dark: true))]
}
RunLoop.main.run(until: Date().addingTimeInterval(1))
for (name, window) in windows { try capture(window, as: name, in: output) }
