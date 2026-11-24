// Internal bridge for compatibility frameworks compiled against this provider.
@_spi(OrielCompatibility)
public func orielAttributedDisplayString(_ value: AttributedString) -> String {
    String(value.characters)
}
