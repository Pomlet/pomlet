extension NSObject: Equatable {
    public static func == (lhs: NSObject, rhs: NSObject) -> Bool {
        lhs.isEqual(rhs) != 0
    }
}
