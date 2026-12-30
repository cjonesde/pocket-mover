import SwiftUI

public struct IconArt: View {
    public init() {}

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(Color(red: 0.98, green: 0.78, blue: 0.24))
                .frame(width: 824, height: 824)
            pocket
                .environment(\.colorScheme, .light)
                .frame(width: 150, height: 291, alignment: .top)
                .clipped()
                .scaleEffect(2.5)
        }
        .frame(width: 1024, height: 1024)
    }

    private var pocket: some View {
        ZStack(alignment: .top) {
            Cable(socket: 290, isConnected: false)
            SideArmHead(hasSecondLens: true)
            Slab(width: 80, height: 212, corner: 19)
                .overlay(alignment: .top) {
                    LiveScreen(width: 60, height: 106, corner: 11, display: .done).padding(.top, 10)
                }
                .overlay(alignment: .bottom) {
                    VStack(spacing: 11) {
                        Circle().fill(.joint).frame(width: 22, height: 22)
                        Capsule().fill(.joint).frame(width: 22, height: 8)
                    }
                    .padding(.bottom, 26)
                }
                .offset(y: 78)
        }
        .frame(width: CameraIllustration.size.width, height: CameraIllustration.size.height, alignment: .top)
    }
}
