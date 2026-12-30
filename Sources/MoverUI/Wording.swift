import MoverCore

func files(_ count: Int) -> String { count == 1 ? "1 file" : "\(count) files" }

extension MoveResult {
    var headline: String {
        if !leftOnCamera.isEmpty { return "\(files(leftOnCamera.count)) could not be moved safely" }
        if moved.isEmpty { return "No files on the camera" }
        return "\(files(moved.count)) \(originalsKept ? "copied" : "moved")"
    }

    func unplugAdvice(camera: String) -> String {
        ejected ? "You can unplug the \(camera)." : "Eject the \(camera) in Finder before you unplug it."
    }
}
