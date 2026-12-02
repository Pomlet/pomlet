import Foundation
private enum Tag: AttributedStringKey {
    typealias Value = String
    static let name = "org.pomlet.test.tag"
}
private struct Scope: AttributeScope { var tag: Tag }
@main struct Regression {
 static func main() {
  let raw = "Aé👨‍👩‍👧‍👦Z"
  var text = AttributedString(raw, attributes: AttributeContainer())
  precondition(Array(text.characters) == Array(raw))
  precondition(Array(text.unicodeScalars) == Array(raw.unicodeScalars))
  precondition(Array(text.utf8) == Array(raw.utf8))
  precondition(Array(text.utf16) == Array(raw.utf16))
  let found = text.range(of: "é👨‍👩‍👧‍👦")!
  text[found][Tag.self] = "marked"
  precondition(text[found][Tag.self] == "marked")
  precondition(text.runs.count == 3)
  let copy = text
  text.replaceSubrange(found, with: AttributedString("XY", attributes: AttributeContainer()))
  precondition(Array(text.characters) == Array("AXYZ"))
  precondition(Array(copy.characters) == Array(raw))
  precondition(copy[found][Tag.self] == "marked")
  var attrs = ScopedAttributeContainer<Scope>()
  attrs.tag = "value"
  precondition(attrs.attributes[Tag.self] == "value")
  precondition(Scope.attributeKeyType(matching: Tag.name) == Tag.self)
  let index: AttributedString.Index? = copy.startIndex
  let range: Range<AttributedString.Index>? = found
  precondition(index != nil && range != nil)
  FileHandle.standardError.write(Data("PASS upstream Unicode/runs/COW/scopes/UTF views\n".utf8))
 }
}
