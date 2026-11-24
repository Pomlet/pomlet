import AppKit
import SwiftUI

struct GenericRoot<Content: View>: View {
    let content: Content

    var body: some View {
        Color.clear
            .sheet(isPresented: .constant(false), onDismiss: nil) { EmptyView() }
            .scrollIndicators(.hidden)
    }
}

struct AlertActionsRoot<Content: View>: View {
    let content: Content

    var body: some View {
        Color.clear.alert(String("fixture"), isPresented: .constant(false)) { EmptyView() }
    }
}

struct AlertMessageRoot<Content: View>: View {
    let content: Content

    var body: some View {
        Color.clear.alert(String("fixture"), isPresented: .constant(false), actions: { EmptyView() }, message: { EmptyView() })
    }
}

@inline(never)
func bodyMetadata<Content: View>(_: Content.Type) -> Any.Type {
    Content.Body.self
}

@inline(never)
func requireViewMetadata<Content: View>(_ content: Content) {
    print("METADATA", String(reflecting: Content.self))
}

@inline(never)
func checkSheet() {
    requireViewMetadata(Color.clear.sheet(isPresented: .constant(false), onDismiss: nil) { EmptyView() })
}

@inline(never)
func checkScrollIndicators() {
    requireViewMetadata(Color.clear.scrollIndicators(.hidden))
}

@inline(never)
func checkAlertActions() {
    requireViewMetadata(Color.clear.alert(String("fixture"), isPresented: .constant(false)) { EmptyView() })
}

@inline(never)
func checkAlertMessage() {
    requireViewMetadata(Color.clear.alert(String("fixture"), isPresented: .constant(false), actions: { EmptyView() }, message: { EmptyView() }))
}

@main
struct OpaqueBodyRegression {
    static func main() {
        print("STAGE generic-body")
        fflush(stdout)
        let type = bodyMetadata(GenericRoot<EmptyView>.self)
        print("BODY", String(reflecting: type))
        print("STAGE sheet")
        fflush(stdout)
        checkSheet()
        print("STAGE scroll-indicators")
        fflush(stdout)
        checkScrollIndicators()
        print("STAGE alert-actions")
        fflush(stdout)
        print("BODY", String(reflecting: bodyMetadata(AlertActionsRoot<EmptyView>.self)))
        checkAlertActions()
        print("STAGE alert-message")
        fflush(stdout)
        print("BODY", String(reflecting: bodyMetadata(AlertMessageRoot<EmptyView>.self)))
        checkAlertMessage()
        _ = NSApplication.shared
        print("STAGE hosting")
        fflush(stdout)
        let host = NSHostingController(rootView: GenericRoot(content: EmptyView()))
        let view = host.view
        precondition(view.frame.size.width.isFinite && view.frame.size.height.isFinite)
        let actionsHost = NSHostingController(rootView: AlertActionsRoot(content: EmptyView()))
        let messageHost = NSHostingController(rootView: AlertMessageRoot(content: EmptyView()))
        _ = actionsHost.view
        _ = messageHost.view
        print("PASS generic associated Body, sheet/scroll/alert opaque metadata, unshown hosting views")
        fflush(stdout)
    }
}
