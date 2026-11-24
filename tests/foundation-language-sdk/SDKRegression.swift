import Foundation
import Darwin
@main struct Regression {
 static func main() {
  fputs("ENTER Locale replacement\n", stderr); fflush(stderr)
  let fixtures: [(String, String?, String, UInt)] = [
   ("en", "en", "en-Latn-US", 1), ("de", "de", "de-Latn-DE", 1),
   ("zh-Hant", "zh", "zh-Hant-TW", 1), ("sr-Latn", "sr", "sr-Latn-RS", 1),
   ("ar", "ar", "ar-Arab-EG", 2), ("und", "und", "en-Latn-US", 1),
   ("", nil, "", 1), ("zz-QQ", "zz", "zz-QQ", 1), ("en_a_locale", "en", "en-Latn-US", 1),
   ("en_US_POSIX", "en", "en-Latn-US", 1),
   ("en-US-u-ca-gregory", "en", "en-Latn-US", 1),
   ("de_DE@currency=USD", "de", "de-Latn-DE", 1),
   ("sr_Latn_RS_REVISED", "sr", "sr-Latn-RS", 1),
   ("zh_Hant_TW_POSIX", "zh", "zh-Hant-TW", 1)
  ]
  for (identifier, code, maximal, direction) in fixtures {
   let value = Locale.Language(identifier: identifier)
   precondition(value.languageCode?.identifier == code)
   precondition(value.maximalIdentifier == maximal)
   precondition(value.characterDirection.rawValue == direction)
   let copy = [value, value]
   precondition(copy[1].maximalIdentifier == maximal)
  }
  precondition(Locale.Language(identifier: "EN") == Locale.Language(identifier: "en"))
  precondition(Locale.Language(identifier: "en") != Locale.Language(identifier: "en_US"))
  fputs("CHECK normalized languages\n", stderr); fflush(stderr)
  var code: Locale.LanguageCode = "EN"
  precondition(code.identifier == "EN" && code == Locale.LanguageCode("en"))
  precondition(Set([code, Locale.LanguageCode("en")]).count == 1)
  code.identifier = "de"
  precondition(code.identifier == "de")
  let region: Locale.Region = "us"
  precondition(region.identifier == "us" && region == Locale.Region("US"))
  let locale = Locale(identifier: "en_US")
  precondition(locale.identifier == "en_US")
  precondition(locale.region?.identifier == "US")
  precondition(locale.language.languageCode?.identifier == "en")
  fputs("CHECK legacy parent\n", stderr); fflush(stderr)
  for _ in 0..<100 {
   let current = Locale.current
   let copy = [current, current]
   precondition(copy[0].identifier == current.identifier)
   let regions: [Locale.Region?] = [current.region, copy[1].region]
   precondition(regions[0] == regions[1])
  }
  precondition("AéZ".range(of: "é", options: [], range: nil, locale: nil) != nil)
  fputs("PASS SDK Locale normalization/ownership/legacy parent\n", stderr); fflush(stderr)
 }
}
