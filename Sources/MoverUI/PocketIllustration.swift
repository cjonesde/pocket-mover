import MoverCore
import SwiftUI

struct PocketIllustration: View {
    static let bottom: CGFloat = 290

    let model: CameraModel
    let display: CameraIllustration.Display

    private var hasTwoLenses: Bool { model.variant != nil }

    var body: some View {
        switch model.generation {
        case 1, 2: slim
        case 3: portrait
        default: landscape
        }
    }

    private var landscape: some View {
        ZStack {
            if hasTwoLenses { dualHead } else { singleHead }
            Slab(width: 56, height: hasTwoLenses ? 30 : 44, corner: 9).centred(y: hasTwoLenses ? 124 : 117)
            Slab(width: 66, height: 158, corner: 13).centred(y: 211)
            Slab(width: 106, height: 64, corner: 9, tone: .joint).centred(y: 149)
            Slab(width: 103, height: 61, corner: 8, tone: .glass).centred(y: 149)
            LiveScreen(width: 92, height: 52, corner: 4, display: display).centred(y: 149)
            RoundButton(diameter: 17).centred(x: 60, y: 199)
            RoundButton(diameter: 17).centred(x: 90, y: 199)
            controls(record: hasTwoLenses ? .recordRed : .recordOrange)
        }
    }

    private var portrait: some View {
        ZStack {
            singleHead
            Slab(width: 60, height: 30, corner: 11).centred(y: 112)
            Slab(width: 70, height: 188, corner: 13).centred(y: 196)
            LiveScreen(width: 60, height: 103, corner: 7, display: display).centred(y: 160)
            controls(record: .recordOrange)
        }
    }

    private var slim: some View {
        ZStack {
            SideArmHead(hasSecondLens: false, accent: model.generation == 2 ? .recordRed : nil).offset(y: 34)
            Slab(width: 62, height: 178, corner: 14).centred(y: 201)
            Slab(width: 54, height: 66, corner: 9, tone: .glass).centred(y: 153)
            LiveScreen(width: 46, height: 46, corner: 3, display: display).centred(y: 158)
            Slab(width: 62, height: 20, corner: 3, tone: .joint).centred(y: 200)
            if model.generation == 2 {
                Slab(width: 15, height: 15, corner: 7.5).centred(x: 60, y: 200)
                Slab(width: 10, height: 10, corner: 5).centred(x: 90, y: 200)
            } else {
                Slab(width: 1, height: 20, corner: 0).centred(x: 87, y: 200)
            }
            RoundButton(diameter: 17, dot: .recordRed).centred(x: 62, y: 226)
            RoundButton(diameter: 17).centred(x: 88, y: 226)
        }
    }

    private func controls(record: Color) -> some View {
        ZStack {
            Slab(width: 17, height: 4, corner: 2, tone: .joint).centred(y: 220)
            RoundButton(diameter: 23).centred(x: 59, y: 239)
            RoundButton(diameter: 17, ring: record).centred(x: 90, y: 240)
        }
    }

    private var dualHead: some View {
        ZStack {
            Slab(width: 92, height: 40, corner: 6, tone: .joint).centred(y: 43)
            Slab(width: 26, height: 30, corner: 2, tone: .glass).centred(y: 92)
            Slab(width: 58, height: 86, corner: 17).centred(y: 43)
            Lens(diameter: 28).centred(y: 24)
            Lens(diameter: 34).centred(y: 61)
            Slab(width: 40, height: 17, corner: 4, tone: .joint).centred(y: 104)
        }
    }

    private var singleHead: some View {
        ZStack {
            Slab(width: 76, height: 40, corner: 6, tone: .joint).centred(y: 28)
            Slab(width: 28, height: 34, corner: 2, tone: .glass).centred(y: 66)
            Slab(width: 52, height: 54, corner: 12).centred(y: 28)
            Slab(width: 43, height: 34, corner: 10, tone: .joint).centred(y: 27)
            Slab(width: 40, height: 31, corner: 9, tone: .glass).centred(y: 27)
            Lens(diameter: 21).centred(y: 27)
            Slab(width: 46, height: 20, corner: 4, tone: .joint).centred(y: 87)
        }
    }
}

struct SideArmHead: View {
    let hasSecondLens: Bool
    var accent: Color?

    var body: some View {
        ZStack(alignment: .top) {
            head.offset(x: -7)
            arm
        }
        .frame(width: CameraIllustration.size.width, height: CameraIllustration.size.height, alignment: .top)
    }

    private var head: some View {
        Slab(width: 70, height: 50, corner: 17)
            .overlay(alignment: .leading) {
                eye(36, ring: 3)
                    .overlay {
                        if let accent { Circle().inset(by: 5).stroke(accent, lineWidth: 1.5) }
                    }
                    .padding(.leading, 7)
            }
            .overlay(alignment: .trailing) {
                if hasSecondLens { eye(15, ring: 2).padding(.trailing, 6) }
            }
    }

    private func eye(_ diameter: CGFloat, ring: CGFloat) -> some View {
        Circle().fill(.glass).frame(width: diameter, height: diameter)
            .overlay(Circle().strokeBorder(.joint, lineWidth: ring))
    }

    private var arm: some View {
        ZStack(alignment: .topLeading) {
            Slab(width: 11, height: 52, corner: 5, tone: .joint).offset(x: 27, y: 16)
            Slab(width: 39, height: 11, corner: 5, tone: .joint).offset(x: -1, y: 57)
            Slab(width: 26, height: 14, corner: 3, tone: .joint).offset(x: -13, y: 66)
        }
        .frame(width: 0, height: 0, alignment: .topLeading)
    }
}
