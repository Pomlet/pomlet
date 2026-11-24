import Foundation
import SwiftUI

private final class Token: @unchecked Sendable {}

private struct HeldLeaf: View {
    let token: Token

    var body: some View { Color.red }
}

private struct NestedScene: View {
    let token: Token

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HeldLeaf(token: token)
                Text(verbatim: "Foreground")
                Color.blue
            }.frame(height: 20)
            Color.white.frame(height: 10)
            Color.black
        }
        .background(Color(.sRGB, red: 1, green: 1, blue: 0, opacity: 1))
        .mask(RoundedRectangle(cornerRadius: 15))
        .shadow(color: .black.opacity(0.5), radius: 3, x: 2, y: 4)
    }
}

@inline(never) private func copyTwice<V: View>(_ view: V) -> [V] { [view, view] }

@main private struct Main {
    @MainActor static func main() {
        print("BACKGROUND STYLE VALUES ENTER")
        fflush(nil)

        var modifier = _BackgroundStyleModifier(style: Color.red, ignoresSafeAreaEdges: [.top, .leading])
        let copy = modifier
        modifier.style = .blue
        modifier.ignoresSafeAreaEdges = .bottom
        precondition(copy.style == Color.red && copy.ignoresSafeAreaEdges == [.top, .leading])

        weak var released: Token?
        autoreleasepool {
            let token = Token()
            released = token
            let values = copyTwice(NestedScene(token: token).body)
            let explicitEdges = copyTwice(HeldLeaf(token: token).background(Color.blue, ignoresSafeAreaEdges: [.bottom, .trailing]))
            withExtendedLifetime((values, explicitEdges)) {
                precondition(released === token)
            }
        }
        precondition(released == nil, "nested background/mask/shadow copies must release their content")

        print("BACKGROUND STYLE VALUES PASS")
        fflush(nil)
    }
}
