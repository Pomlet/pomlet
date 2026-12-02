import Foundation
@main struct Regression {
 static func main() {
  let raw = "Aé👨‍👩‍👧‍👦Z"
  var text = AttributedString(raw, attributes: AttributeContainer())
  let nilRange: Range<AttributedString.Index>? = nil
  precondition(nilRange == nil)
  precondition(Array(text.characters) == Array(raw))
  let found = text.range(of: "é👨‍👩‍👧‍👦")!
  let url = URL(string: "https://example.org/pomlet")!
  text[found].link = url
  precondition(text[found].link == url)
  let copy = text
  text.replaceSubrange(found, with: AttributedString("XY", attributes: AttributeContainer()))
  precondition(Array(text.characters) == Array("AXYZ"))
  precondition(Array(copy.characters) == Array(raw))
  precondition(copy[found].link == url)
  var morphology = Morphology()
  morphology.grammaticalGender = .feminine
  morphology.number = .plural
  let rule = InflectionRule(morphology: morphology)
  precondition(rule == .explicit(morphology))
  precondition(Set([rule, rule]).count == 1)
  FileHandle.standardError.write(Data("PASS SDK upstream Index/range/Unicode/COW/link/Morphology\n".utf8))
 }
}
