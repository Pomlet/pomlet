#include <CoreServices/UnicodeConverter.h>
#include <CarbonCore/TextCommon.h>
#include <CarbonCore/TextEncodingConverter.h>
#include <CarbonCore/MacErrors.h>
#include <cstdio>

struct OpaqueTextToUnicodeInfo {
    TECObjectRef converter;
};

extern "C" OSStatus CreateTextToUnicodeInfo(ConstUnicodeMappingPtr iUnicodeMapping, TextToUnicodeInfo *oTextToUnicodeInfo)
{
    if (!iUnicodeMapping || !oTextToUnicodeInfo)
        return paramErr;
    OpaqueTextToUnicodeInfo *info = new OpaqueTextToUnicodeInfo;
    OSStatus status = TECCreateConverter(&info->converter, iUnicodeMapping->otherEncoding,
                                         iUnicodeMapping->unicodeEncoding);
    if (status != noErr) {
        delete info;
        *oTextToUnicodeInfo = nullptr;
        return status;
    }
    *oTextToUnicodeInfo = info;
    return noErr;
}

extern "C" OSStatus CreateTextToUnicodeInfoByEncoding(TextEncoding iEncoding, TextToUnicodeInfo *oTextToUnicodeInfo)
{
    UnicodeMapping mapping = {
        CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF16Format),
        iEncoding,
        0
    };
    return CreateTextToUnicodeInfo(&mapping, oTextToUnicodeInfo);
}

OSStatus CreateUnicodeToTextInfo(ConstUnicodeMappingPtr iUnicodeMapping, UnicodeToTextInfo *oUnicodeToTextInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);

    printf("Encoding: %02x, other encoding: %02x, version: %02x\n",
            iUnicodeMapping->unicodeEncoding,
            iUnicodeMapping->otherEncoding,
            iUnicodeMapping->mappingVersion);

    return 0;
}

OSStatus CreateUnicodeToTextInfoByEncoding(TextEncoding iEncoding, UnicodeToTextInfo *oUnicodeToTextInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus CreateUnicodeToTextRunInfo(ItemCount iNumberOfMappings,
                                    const UnicodeMapping iUnicodeMappings[],
                                    UnicodeToTextRunInfo * oUnicodeToTextInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus CreateUnicodeToTextRunInfoByEncoding(ItemCount iNumberOfEncodings,
                                              const TextEncoding iEncodings[],
                                              UnicodeToTextRunInfo *oUnicodeToTextInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus CreateUnicodeToTextRunInfoByScriptCode(ItemCount iNumberOfScriptCodes,
                                                const ScriptCode iScripts[],
                                                UnicodeToTextRunInfo *oUnicodeToTextInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus ChangeTextToUnicodeInfo(TextToUnicodeInfo ioTextToUnicodeInfo, ConstUnicodeMappingPtr iUnicodeMapping)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus ChangeUnicodeToTextInfo(UnicodeToTextInfo ioUnicodeToTextInfo, ConstUnicodeMappingPtr iUnicodeMapping)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus DisposeTextToUnicodeInfo(TextToUnicodeInfo *ioTextToUnicodeInfo)
{
    if (!ioTextToUnicodeInfo || !*ioTextToUnicodeInfo)
        return paramErr;
    OpaqueTextToUnicodeInfo *info = *ioTextToUnicodeInfo;
    TECDisposeConverter(info->converter);
    delete info;
    *ioTextToUnicodeInfo = nullptr;
    return noErr;
}

OSStatus DisposeUnicodeToTextInfo(UnicodeToTextInfo *ioUnicodeToTextInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus DisposeUnicodeToTextRunInfo(UnicodeToTextRunInfo * ioUnicodeToTextRunInfo)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}

OSStatus ConvertFromTextToUnicode(TextToUnicodeInfo iTextToUnicodeInfo,
                                  ByteCount iSourceLen,
                                  ConstLogicalAddress iSourceStr,
                                  OptionBits iControlFlags,
                                  ItemCount iOffsetCount,
                                  const ByteOffset iOffsetArray[],
                                  ItemCount *oOffsetCount,
                                  ByteOffset oOffsetArray[],
                                  ByteCount iOutputBufLen,
                                  ByteCount *oSourceRead,
                                  ByteCount *oUnicodeLen,
                                  UniChar oUnicodeStr[])
{
    (void)iControlFlags;
    (void)iOffsetCount;
    (void)iOffsetArray;
    (void)oOffsetArray;
    if (!iTextToUnicodeInfo || (!iSourceStr && iSourceLen) || (!oUnicodeStr && iOutputBufLen))
        return paramErr;
    if (oOffsetCount)
        *oOffsetCount = 0;
    ByteCount sourceRead = 0;
    ByteCount unicodeLength = 0;
    OSStatus status = TECConvertText(iTextToUnicodeInfo->converter,
                                     (ConstTextPtr)iSourceStr, iSourceLen, &sourceRead,
                                     (TextPtr)oUnicodeStr, iOutputBufLen, &unicodeLength);
    if (oSourceRead)
        *oSourceRead = sourceRead;
    if (oUnicodeLen)
        *oUnicodeLen = unicodeLength;
    return status;
}

OSStatus ConvertFromUnicodeToText(UnicodeToTextInfo iUnicodeToTextInfo,
                                  ByteCount iUnicodeLen,
                                  const UniChar iUnicodeStr[],
                                  OptionBits iControlFlags,
                                  ItemCount iOffsetCount,
                                  const ByteOffset iOffsetArray[],
                                  ItemCount *oOffsetCount,
                                  ByteOffset oOffsetArray[],
                                  ByteCount iOutputBufLen,
                                  ByteCount *oInputRead,
                                  ByteCount *oOutputLen,
                                  LogicalAddress oOutputStr)
{
    printf("STUB %s\n", __PRETTY_FUNCTION__);
    return 0;
}
