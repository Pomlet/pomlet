// TECGetTextEncodingFromInternetName (CarbonCore, Text Encoding
// Converter) reads IANA charset names and aliases case-insensitively, undoes
// TECGetTextEncodingInternetName, and rejects unknown names and NULL arguments.
#include <CoreServices/CoreServices.h>
#include <stdio.h>
#include <string.h>

static int failures;
#define CHECK(cond) do { if (!(cond)) { printf("FAIL: %s\n", #cond); failures++; } else printf("PASS: %s\n", #cond); } while (0)

static OSStatus lookup(const char *name, TextEncoding *encoding) {
    Str255 pstring;
    pstring[0] = (unsigned char) strlen(name);
    memcpy(pstring + 1, name, pstring[0]);
    return TECGetTextEncodingFromInternetName(encoding, pstring);
}

int main(void) {
    TextEncoding utf8 = CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF8Format);
    TextEncoding encoding = 0;
    CHECK(lookup("UTF-8", &encoding) == noErr && encoding == utf8);
    CHECK(lookup("utf-8", &encoding) == noErr && encoding == utf8);
    CHECK(lookup("latin1", &encoding) == noErr && encoding == kTextEncodingISOLatin1);
    CHECK(lookup("Shift_JIS", &encoding) == noErr && encoding == kCFStringEncodingShiftJIS);

    TextEncoding round[] = { utf8, kTextEncodingISOLatin1, kTextEncodingWindowsLatin1, kTextEncodingMacRoman,
        CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF16LEFormat) };
    for (size_t i = 0; i < sizeof(round) / sizeof(round[0]); i++) {
        Str255 name;
        TextEncoding back = 0;
        CHECK(TECGetTextEncodingInternetName(round[i], name) == noErr);
        CHECK(TECGetTextEncodingFromInternetName(&back, name) == noErr && back == round[i]);
    }

    encoding = 0x1234;
    CHECK(lookup("no-such-charset", &encoding) == kTextUnsupportedEncodingErr && encoding == 0x1234);
    CHECK(TECGetTextEncodingFromInternetName(NULL, "\005UTF-8") == paramErr);
    CHECK(TECGetTextEncodingFromInternetName(&encoding, NULL) == paramErr);

    printf("%s\n", failures ? "FAILED" : "ALL PASSED");
    return failures != 0;
}
