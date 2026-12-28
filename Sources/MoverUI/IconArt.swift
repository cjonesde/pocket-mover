import SwiftUI

public struct IconArt: View {
    public init() {}

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(Color(red: 0.98, green: 0.78, blue: 0.24))
                .frame(width: 824, height: 824)
            PocketIllustration(display: .done, isConnected: false)
                .environment(\.colorScheme, .light)
                .frame(width: 150, height: 291, alignment: .top)
                .clipped()
                .scaleEffect(2.5)
        }
        .frame(width: 1024, height: 1024)
    }
}
