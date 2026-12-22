import Foundation

// A label leading and its content trailing, as forms lay out a labeled value.
public struct LabeledContent<Label, Content> {
    fileprivate let label: Label
    fileprivate let content: Content
}

extension LabeledContent: View where Label: View, Content: View {
    public var body: some View {
        HStack { TupleView((label, Spacer(), content)) }
    }
}

public extension LabeledContent where Label: View, Content: View {
    init(content: () -> Content, label: () -> Label) {
        self.init(label: label(), content: content())
    }
}

public extension LabeledContent where Label == Text, Content: View {
    @_disfavoredOverload init<S: StringProtocol>(_ title: S, content: () -> Content) {
        self.init(label: Text(title), content: content())
    }
}

// Forms show their rows in one column, so the columns style lays them out like the grouped one.
public struct ColumnsFormStyle: FormStyle {
    nonisolated public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) { configuration.content }.padding(20)
    }
}

public extension FormStyle where Self == ColumnsFormStyle {
    nonisolated static var columns: ColumnsFormStyle { ColumnsFormStyle() }
}
