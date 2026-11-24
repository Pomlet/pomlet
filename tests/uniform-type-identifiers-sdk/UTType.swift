import Foundation
#if !ORIEL_OWNED_RUNTIME
import UniformTypeIdentifiers
#endif

private struct Attributes {
    let title: String
    let contentType: UTType
    let created: Date?
    let creator: String?
    let fileSize: Double?
    let thumbnail: Data?
    let keywords: [String]?
    let contentDescription: String?
}

@main struct Probe {
    static func main() {
        fputs("UTTYPE ENTER\n", stderr)
        precondition(MemoryLayout<UTType>.size == 8)
        precondition(MemoryLayout<UTType>.stride == 8)
        precondition(MemoryLayout<UTType>.alignment == 8)
        let value = UTType("public.png")!
        let copies = Array(repeating: value, count: 20)
        precondition(copies.allSatisfy { $0.identifier == "public.png" })
        precondition(value == .png && Set(copies).count == 1)
        precondition(value.conforms(to: .image) && value.conforms(to: .data))
        precondition(value.conforms(to: value) && !value.conforms(to: .text))
        precondition(UTType(filenameExtension: "png") == value)
        precondition(UTType(filenameExtension: "png", conformingTo: .image) == value)
        precondition(UTType("not registered") == nil && UTType("") == nil)
        precondition(UTType("org.oriel.nonexistent") == nil)

        let reference = value._bridgeToObjectiveC()
        precondition(reference.identifier == value.identifier)
        var roundTrip: UTType?
        UTType._forceBridgeFromObjectiveC(reference, result: &roundTrip)
        precondition(roundTrip == value)
        precondition(UTType._conditionallyBridgeFromObjectiveC(reference, result: &roundTrip))
        precondition(UTType._unconditionallyBridgeFromObjectiveC(reference) == value)

        weak var released: UTTypeReference?
        autoreleasepool {
            let temporary = UTType("public.png")!
            released = temporary._bridgeToObjectiveC()
            let retainedCopies = Array(repeating: temporary, count: 128)
            precondition(retainedCopies.last?.identifier == "public.png")
        }
        #if ORIEL_DARLING
        precondition(released == nil)
        #endif

        for constant in [UTType.item, .content, .data, .text, .plainText, .image,
                         .pdf, .png, .jpeg, .rtf, .json, .commaSeparatedText, .heic, .heif] {
            precondition(!constant.identifier.isEmpty)
            precondition(constant._bridgeToObjectiveC().identifier == constant.identifier)
        }
        precondition(UTType.pdf.conforms(to: .data) && UTType.pdf.conforms(to: .content))
        precondition(UTType.heic.conforms(to: .image) && UTType.heic.conforms(to: .data))
        precondition(UTType.heif.conforms(to: .image) && !UTType.heif.conforms(to: .text))
        precondition(UTType(filenameExtension: "pdf") == .pdf)
        precondition(UTType(filenameExtension: "heic") == .heic)
        precondition(UTType(filenameExtension: "hif") == .heif)

        let docx = UTType(filenameExtension: "docx")!
        precondition(docx.conforms(to: .data))
        #if ORIEL_DARLING
        precondition(docx.identifier == "com.microsoft.word.openxmlformats.wordprocessingml.document")
        #endif
        let attributes = Attributes(title: "Local document", contentType: docx, created: nil,
                                    creator: nil, fileSize: nil, thumbnail: nil,
                                    keywords: nil, contentDescription: nil)
        precondition(attributes.contentType == docx && MemoryLayout<Attributes>.size > 8)
        print("UTTYPE SDK PASS layout=8/8/8 docx=\(docx.identifier) copies+bridge+ARC+attributes")
    }
}
