#include <CoreServices/CoreServices.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static TextEncoding unicode(TextEncodingFormat format)
{
    return CreateTextEncoding(kTextEncodingUnicodeDefault, kUnicodeNoSubset, format);
}

static void convertBytes(TextEncoding inputEncoding, const unsigned char *input,
                         unsigned inputSize, const unsigned char *expected,
                         unsigned expectedSize)
{
    TECObjectRef converter = NULL;
    assert(TECCreateConverter(&converter, inputEncoding, unicode(kUnicodeUTF8Format)) == noErr);
    unsigned char output[32];
    ByteCount consumed = 0, produced = 0;
    assert(TECConvertText(converter, input, inputSize, &consumed,
                          output, sizeof(output), &produced) == noErr);
    assert(consumed == inputSize && produced == expectedSize);
    assert(memcmp(output, expected, expectedSize) == 0);
    assert(TECConvertText(converter, input, inputSize, NULL,
                          output, sizeof(output), &produced) == noErr);
    assert(produced == expectedSize && memcmp(output, expected, expectedSize) == 0);
    assert(TECDisposeConverter(converter) == noErr);
}

int main(void)
{
    TECObjectRef converter = NULL;
    assert(TECCreateConverter(&converter, unicode(kUnicodeUTF8Format), unicode(kUnicodeUTF16LEFormat)) == noErr);
    unsigned char input[360], expected[360], output[512];
    for (unsigned i = 0; i < 180; ++i) {
        input[2 * i] = 0xC3; input[2 * i + 1] = 0xA9;
        expected[2 * i] = 0xE9; expected[2 * i + 1] = 0;
    }
    ByteCount consumed = 0, produced = 0;
    memset(output, 0xA5, sizeof(output));
    assert(TECConvertText(converter, input, sizeof(input), &consumed,
                          output, sizeof(output), &produced) == noErr);
    assert(consumed == sizeof(input) && produced == sizeof(expected));
    assert(memcmp(output, expected, sizeof(expected)) == 0 && output[360] == 0xA5);
    assert(TECDisposeConverter(converter) == noErr);
    assert(TECCreateConverter(NULL, unicode(kUnicodeUTF8Format), unicode(kUnicodeUTF16LEFormat)) == paramErr);

    unsigned char source[160], utf8[240], joined[240];
    for (unsigned i = 0; i < 80; ++i) {
        unsigned unit = 0x20AC + i % 8;
        source[2 * i] = unit & 0xFF; source[2 * i + 1] = unit >> 8;
        utf8[3 * i] = 0xE2; utf8[3 * i + 1] = 0x80 | ((unit >> 6) & 0x3F);
        utf8[3 * i + 2] = 0x80 | (unit & 0x3F);
    }
    assert(TECCreateConverter(&converter, unicode(kUnicodeUTF16LEFormat), unicode(kUnicodeUTF8Format)) == noErr);
    unsigned read = 0, written = 0;
    for (unsigned call = 0; call < 100 && written < sizeof(joined); ++call) {
        unsigned char guarded[7];
        memset(guarded, 0xA5, sizeof(guarded));
        assert(TECConvertText(converter, source + read, sizeof(source) - read,
                              &consumed, guarded + 1, 5, &produced) == noErr);
        assert(consumed <= sizeof(source) - read && produced <= 5);
        assert(guarded[0] == 0xA5 && guarded[6] == 0xA5);
        assert(written + produced <= sizeof(joined));
        memcpy(joined + written, guarded + 1, produced);
        read += consumed; written += produced;
    }
    assert(read == sizeof(source) && written == sizeof(joined));
    assert(memcmp(joined, utf8, sizeof(joined)) == 0);
    assert(TECFlushText(converter, output, sizeof(output), &produced) == noErr && produced == 0);
    assert(TECConvertText(converter, NULL, 1, NULL, output, sizeof(output), &produced) == paramErr && produced == 0);
    assert(TECConvertText(converter, NULL, 0, NULL, NULL, 0, &produced) == noErr && produced == 0);
    assert(TECConvertText(converter, NULL, 0, NULL, output, sizeof(output), NULL) == paramErr);
    assert(TECDisposeConverter(converter) == noErr);
    assert(TECDisposeConverter(NULL) == paramErr);

    const unsigned char cp1252[] = { 0x80, 0x82 }, cpExpected[] = { 0xE2, 0x82, 0xAC, 0xE2, 0x80, 0x9A };
    const unsigned char mac[] = { 0x8E }, accent[] = { 0xC3, 0xA9 };
    const unsigned char latin[] = { 0xE9 }, ascii[] = { 'A', 'B', 'C' };
    convertBytes(kTextEncodingWindowsLatin1, cp1252, sizeof(cp1252), cpExpected, sizeof(cpExpected));
    convertBytes(kTextEncodingMacRoman, mac, sizeof(mac), accent, sizeof(accent));
    convertBytes(kTextEncodingISOLatin1, latin, sizeof(latin), accent, sizeof(accent));
    convertBytes(kTextEncodingUS_ASCII, ascii, sizeof(ascii), ascii, sizeof(ascii));
    const unsigned char utf16be[] = { 0, 'A', 0x20, 0xAC }, euro[] = { 'A', 0xE2, 0x82, 0xAC };
    convertBytes(unicode(kUnicodeUTF16BEFormat), utf16be, sizeof(utf16be), euro, sizeof(euro));

    const unsigned char internetName[] = { 5, 'U', 'T', 'F', '-', '8' };
    TextEncoding namedEncoding = 0;
    assert(TECGetTextEncodingFromInternetName(&namedEncoding, internetName) == noErr);
    assert(namedEncoding == unicode(kUnicodeUTF8Format));
    Str255 recoveredName;
    assert(TECGetTextEncodingInternetName(namedEncoding, recoveredName) == noErr);
    assert(recoveredName[0] == 5 && memcmp(recoveredName + 1, "UTF-8", 5) == 0);

    TECSnifferObjectRef sniffer = NULL;
    assert(TECCreateSniffer(&sniffer, NULL, 0) == noErr && sniffer != NULL);
    assert(TECSniffTextEncoding(sniffer, NULL, 0, NULL, 0, NULL, 0, NULL, 0) == noErr);
    assert(TECDisposeSniffer(sniffer) == noErr);
    TextEncoding encodings[] = { unicode(kUnicodeUTF8Format), kTextEncodingUS_ASCII };
    ItemCount errors[2], features[2];
    const unsigned char malformed[] = { 0xC0, 0xAF };
    assert(TECCreateSniffer(&sniffer, encodings, 2) == noErr);
    assert(TECSniffTextEncoding(sniffer, malformed, 2, encodings, 2, errors, 99, features, 99) == noErr);
    assert(errors[0] == 2 && errors[1] == 2);
    assert(TECDisposeSniffer(sniffer) == noErr);
    puts("PASS: SDK Carbon text multi-block counts, short buffers, encoding bytes and sniffer guards");
    return 0;
}
