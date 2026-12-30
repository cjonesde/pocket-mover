import Foundation
import Testing
@testable import MoverCore

@Suite struct CameraModelTests {
    @Test(arguments: [
        ("OsmoPocket4P-ABC123", "Osmo Pocket 4P"),
        ("Pocket4P", "Osmo Pocket 4P"),
        ("OsmoPocket4-ABC123", "Osmo Pocket 4"),
        ("OsmoPocket3-ABC123", "Osmo Pocket 3"),
        ("DJI Pocket 2", "DJI Pocket 2"),
        ("OsmoPocket", "Osmo Pocket"),
        ("OsmoAction6-ABC123", "Osmo Action 6"),
        ("Osmo Action 5 Pro", "Osmo Action 5 Pro"),
        ("OsmoAction4", "Osmo Action 4"),
        ("OsmoAction3", "Osmo Action 3"),
        ("DJI Action 2", "DJI Action 2"),
        ("OsmoAction", "Osmo Action"),
        ("OsmoNano", "Osmo Nano"),
        ("OsmoNano2", "Osmo Nano 2"),
        ("OsmoNano128", "Osmo Nano"),
        ("Osmo360", "Osmo 360"),
        ("Osmo 360 Ⅱ", "Osmo 360 II"),
    ])
    func recognises(reported: String, expected: String) {
        #expect(CameraModel(reportedName: reported)?.name == expected)
    }

    @Test(arguments: ["OsmoWear_SN:NANO360", "DJIMini4-POCKET3", "SD_Card", "InternalStorage", "DJI Avata 360", ""])
    func ignoresOtherNamesAndSerialNumbers(reported: String) {
        #expect(CameraModel(reportedName: reported) == nil)
    }

    @Test func findsTheNanoWhenItsCardIsListedFirst() {
        let camera = CameraFinder.identify(product: "OsmoWear_SN:ABC123", volumes: ["SD_Card", "OsmoNano"])
        #expect(camera.name == "Osmo Nano")
        #expect(camera.model?.family == .nano)
    }

    @Test func namesAnUnknownCameraWithoutItsSerialNumber() {
        let camera = CameraFinder.identify(product: "OsmoFuture9-ABC123", volumes: ["Untitled"])
        #expect(camera.name == "Osmo Future 9")
        #expect(camera.model == nil)
    }
}
