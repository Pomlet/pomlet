/*
This file is part of Darling.

Copyright (C) 2017 Lubos Dolezel

Darling is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

Darling is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

#include <CarbonCore/TextEncodingConverter.h>
#include <unicode/ucnv.h>
#include <unicode/normalizer2.h>
#include <CarbonCore/MacErrors.h>
#include <CoreFoundation/CFString.h>
#include <CoreFoundation/CFStringEncodingExt.h>
#include <algorithm>
#include <cctype>
#include <cstring>
#include <limits>
#include <string>
#include <vector>

struct OpaqueTECObjectRef
{
	UConverter* inputConverter;
	UConverter* outputConverter;
	const UNormalizer2* normalizer;
	UChar buffer[64];
	size_t bufferUsed;
	bool outputPending;
};

struct OpaqueTECSnifferObjectRef
{
	std::vector<TextEncoding> encodings;
};

static UConverter* createConverter(TextEncodingBase base, TextEncodingFormat format)
{
	UErrorCode error = U_ZERO_ERROR;
	switch (base)
	{
		case 0x0000:
			return ucnv_open("macintosh", &error);
		case 0x0201:
			return ucnv_open("ISO-8859-1", &error);
		case 0x0500:
			return ucnv_open("windows-1252", &error);
		case 0x0600:
			return ucnv_open("US-ASCII", &error);
		case kTextEncodingUnicodeDefault:
		{
			const char* enc;

			switch (format)
			{
				case kUnicodeUTF16Format:
					enc = "UTF-16";
					break;
				case kUnicodeUTF7Format:
					enc = "UTF-7";
					break;
			   	case kUnicodeUTF8Format:
					enc = "UTF-8";
					break;
			   	case kUnicodeUTF32Format:
					enc = "UTF-32";
					break;
				case kUnicodeUTF16BEFormat:
					enc = "UTF-16BE";
					break;
			  	case kUnicodeUTF16LEFormat:
					enc = "UTF-16LE";
					break;
				case kUnicodeUTF32BEFormat:
					enc = "UTF-32BE";
					break;
				case kUnicodeUTF32LEFormat:
					enc = "UTF-32LE";
					break;
				default:
					return NULL;
			}

			return ucnv_open(enc, &error);
		}
		default:
			return NULL;
	}
}

OSStatus TECCreateConverter(TECObjectRef *newEncodingConverter, TextEncoding inputEncoding, TextEncoding outputEncoding)
{
	if (newEncodingConverter == NULL)
		return paramErr;
	*newEncodingConverter = NULL;

	TextEncodingFormat format;
	TextEncodingBase base;
	TextEncodingVariant variant;
	OpaqueTECObjectRef* obj = new OpaqueTECObjectRef;

	obj->inputConverter = obj->outputConverter = NULL;
	obj->normalizer = NULL;
	obj->bufferUsed = 0;
	obj->outputPending = false;

	format = GetTextEncodingFormat(inputEncoding);
	base = GetTextEncodingBase(inputEncoding);
	variant = GetTextEncodingVariant(inputEncoding);

	obj->inputConverter = createConverter(base, format);
	if (!obj->inputConverter)
	{
		TECDisposeConverter(obj);
		*newEncodingConverter = NULL;
		return unimpErr;
	}

	format = GetTextEncodingFormat(outputEncoding);
	base = GetTextEncodingBase(outputEncoding);
	variant = GetTextEncodingVariant(outputEncoding);

	obj->outputConverter = createConverter(base, format);
	if (!obj->outputConverter)
	{
		TECDisposeConverter(obj);
		*newEncodingConverter = NULL;
		return unimpErr;
	}

	if (base == kTextEncodingUnicodeDefault)
	{
		switch (variant)
		{
			case kUnicodeNoSubset:
				break;
			case kUnicodeNormalizationFormD:
			{
				UErrorCode error = U_ZERO_ERROR;
				obj->normalizer = unorm2_getNFDInstance(&error);
				break;
			}
			case kUnicodeNormalizationFormC:
			{
				UErrorCode error = U_ZERO_ERROR;
				obj->normalizer = unorm2_getNFCInstance(&error);
				break; 
			}
			case kUnicodeHFSPlusDecompVariant:
			case kUnicodeHFSPlusCompVariant:
			{
				UErrorCode error = U_ZERO_ERROR;
				obj->normalizer = unorm2_getNFKDInstance(&error);
				break;
			}
		}
	}

	*newEncodingConverter = obj;
	return noErr;
}

OSStatus TECConvertText(TECObjectRef encodingConverter, ConstTextPtr inputBuffer,
		ByteCount inputBufferLength, ByteCount *actualInputLength,
		TextPtr outputBuffer, ByteCount outputBufferLength, ByteCount *actualOutputLength)
{
	ByteCount ignoredInputLength = 0;
	if (actualInputLength == NULL)
		actualInputLength = &ignoredInputLength;
	*actualInputLength = 0;
	if (actualOutputLength == NULL)
		return paramErr;
	*actualOutputLength = 0;
	if (encodingConverter == NULL ||
		(inputBufferLength != 0 && inputBuffer == NULL) ||
		(outputBufferLength != 0 && outputBuffer == NULL))
		return paramErr;

	while (outputBufferLength > 0)
	{
		if (encodingConverter->bufferUsed > 0 || encodingConverter->outputPending)
		{
			// flush buffer
			UErrorCode error = U_ZERO_ERROR;
			char* target = (char*) outputBuffer;
			const UChar* source = encodingConverter->buffer;
			ByteCount inputUsed;


			ucnv_fromUnicode(encodingConverter->outputConverter,
					&target, target + outputBufferLength,
					&source, source + encodingConverter->bufferUsed,
					NULL, false, &error);

			if (error != U_ZERO_ERROR && error != U_BUFFER_OVERFLOW_ERROR)
				return paramErr;

			ByteCount outputUsed = target - ((char*)outputBuffer);
			*actualOutputLength += outputUsed;
			encodingConverter->outputPending = error == U_BUFFER_OVERFLOW_ERROR;

			inputUsed = source - encodingConverter->buffer;
			if (inputUsed < encodingConverter->bufferUsed)
			{
				memmove(encodingConverter->buffer,
						encodingConverter->buffer + inputUsed,
						(encodingConverter->bufferUsed - inputUsed) * sizeof(UChar));
			}
			encodingConverter->bufferUsed -= inputUsed;
			outputBuffer += outputUsed;
			outputBufferLength -= outputUsed;

			if (error == U_BUFFER_OVERFLOW_ERROR)
				break;
		}

		if (inputBufferLength <= 0)
			break;

		// Consume input
		{
			UChar* target = encodingConverter->buffer + encodingConverter->bufferUsed;
			const char* source = (const char*) inputBuffer;
			UErrorCode error = U_ZERO_ERROR;

			ucnv_toUnicode(encodingConverter->inputConverter,
					&target, encodingConverter->buffer + (sizeof(encodingConverter->buffer) / sizeof(encodingConverter->buffer[0])),
					&source, source + inputBufferLength,
					NULL, false, &error);

			if (error != U_ZERO_ERROR && error != U_BUFFER_OVERFLOW_ERROR)
				return paramErr;

			encodingConverter->bufferUsed += target - (encodingConverter->buffer + encodingConverter->bufferUsed);
			*actualInputLength += source - ((const char*)inputBuffer);
			inputBufferLength -= source - ((const char*)inputBuffer);
			inputBuffer = (ConstTextPtr) source;
		}

		// TODO: normalize
		// Normalization may cause the data to no longer fit into our internal buffer :-/
	}

	return noErr;
}

OSStatus TECFlushText(TECObjectRef encodingConverter, TextPtr outputBuffer, ByteCount outputBufferLength, ByteCount *actualOutputLength)
{
	return TECConvertText(encodingConverter, NULL, 0, NULL, outputBuffer, outputBufferLength, actualOutputLength);
}

OSStatus TECClearConverterContextInfo(TECObjectRef conv)
{
	if (!conv)
		return paramErr;
	conv->bufferUsed = 0;
	conv->outputPending = false;
	if (conv->inputConverter)
		ucnv_reset(conv->inputConverter);
	if (conv->outputConverter)
		ucnv_reset(conv->outputConverter);
	return noErr;
}

OSStatus TECDisposeConverter(TECObjectRef conv)
{
	if (conv == NULL)
		return paramErr;

	ucnv_close(conv->inputConverter);
	ucnv_close(conv->outputConverter);
	delete conv;
	return noErr;
}

// Darling has no tables of the encodings each region's web uses, so none are
// available: the call reports the missing table, as the Text Encoding
// Converter does for data it does not have, and callers use their default.
OSStatus TECGetWebTextEncodings(RegionCode locale, TextEncoding *availableEncodings, ItemCount maxAvailableEncodings, ItemCount *actualAvailableEncodings)
{
	(void) locale;
	(void) availableEncodings;
	(void) maxAvailableEncodings;
	if (actualAvailableEncodings != NULL)
		*actualAvailableEncodings = 0;
	return kTECMissingTableErr;
}

OSStatus TECGetTextEncodingInternetName(TextEncoding textEncoding, Str255 encodingName)
{
	if (!encodingName)
		return paramErr;
	const char* name = nullptr;
	TextEncodingBase base = GetTextEncodingBase(textEncoding);
	TextEncodingFormat format = GetTextEncodingFormat(textEncoding);
	if (base == kTextEncodingUnicodeDefault) {
		switch (format) {
			case kUnicodeUTF8Format: name = "UTF-8"; break;
			case kUnicodeUTF16LEFormat: name = "UTF-16LE"; break;
			case kUnicodeUTF16BEFormat: name = "UTF-16BE"; break;
			default: name = "UTF-16"; break;
		}
	} else if (base == 0x0201)
		name = "ISO-8859-1";
	else if (base == 0x0500)
		name = "windows-1252";
	else if (base == 0x0600)
		name = "US-ASCII";
	else if (base == 0x0000)
		name = "macintosh";
	else
		return kTextUnsupportedEncodingErr;
	size_t length = std::min<size_t>(strlen(name), 255);
	encodingName[0] = static_cast<unsigned char>(length);
	memcpy(encodingName + 1, name, length);
	return noErr;
}

// CFStringEncoding values are TextEncodings, so CoreFoundation's case-insensitive IANA
// table (names and aliases) gives the encoding.
OSStatus TECGetTextEncodingFromInternetName(TextEncoding *encoding, ConstStr255Param internetName)
{
	if (!encoding || !internetName)
		return paramErr;

	CFStringRef name = CFStringCreateWithPascalString(kCFAllocatorDefault, internetName, kCFStringEncodingASCII);
	if (!name)
		return kTextUnsupportedEncodingErr;

	CFStringEncoding found = CFStringConvertIANACharSetNameToEncoding(name);
	CFRelease(name);
	if (found == kCFStringEncodingInvalidId)
		return kTextUnsupportedEncodingErr;

	*encoding = found;
	return noErr;
}

static const TextEncoding kAvailableSniffers[] = {
	CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF8Format),
	CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF16Format),
	CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF16LEFormat),
	CreateTextEncoding(kTextEncodingUnicodeDefault, kTextEncodingDefaultVariant, kUnicodeUTF16BEFormat),
	CreateTextEncoding(0x0500, 0, 0), // Windows-1252
	CreateTextEncoding(0x0201, 0, 0), // ISO-8859-1
	CreateTextEncoding(0x0600, 0, 0), // US-ASCII
	CreateTextEncoding(0x0000, 0, 0), // MacRoman
};

OSStatus TECCountAvailableSniffers(ItemCount *numberAvailableSniffers)
{
	if (!numberAvailableSniffers)
		return paramErr;
	*numberAvailableSniffers = sizeof(kAvailableSniffers) / sizeof(kAvailableSniffers[0]);
	return noErr;
}

OSStatus TECGetAvailableSniffers(TextEncoding availableSniffers[], ItemCount maxAvailableSniffers, ItemCount *actualAvailableSniffers)
{
	if (!actualAvailableSniffers || (maxAvailableSniffers && !availableSniffers))
		return paramErr;
	const ItemCount count = std::min<ItemCount>(maxAvailableSniffers, sizeof(kAvailableSniffers) / sizeof(kAvailableSniffers[0]));
	std::copy(kAvailableSniffers, kAvailableSniffers + count, availableSniffers);
	*actualAvailableSniffers = count;
	return noErr;
}

OSStatus TECCreateSniffer(TECSnifferObjectRef *encodingSniffer, const TextEncoding testEncodings[], ItemCount numTextEncodings)
{
	if (!encodingSniffer || (numTextEncodings && !testEncodings))
		return paramErr;
	auto *sniffer = new OpaqueTECSnifferObjectRef;
	if (numTextEncodings != 0)
		sniffer->encodings.assign(testEncodings, testEncodings + numTextEncodings);
	*encodingSniffer = sniffer;
	return noErr;
}

OSStatus TECClearSnifferContextInfo(TECSnifferObjectRef encodingSniffer)
{
	return encodingSniffer ? noErr : paramErr;
}

OSStatus TECDisposeSniffer(TECSnifferObjectRef encodingSniffer)
{
	delete encodingSniffer;
	return noErr;
}

static ItemCount utf8Errors(const UInt8 *data, ByteCount length)
{
	ItemCount errors = 0;
	for (ByteCount i = 0; i < length;) {
		const UInt8 first = data[i];
		ByteCount continuationCount;
		UInt32 scalar;
		if (first < 0x80) {
			++i;
			continue;
		} else if (first >= 0xc2 && first <= 0xdf) {
			continuationCount = 1;
			scalar = first & 0x1f;
		} else if (first >= 0xe0 && first <= 0xef) {
			continuationCount = 2;
			scalar = first & 0x0f;
		} else if (first >= 0xf0 && first <= 0xf4) {
			continuationCount = 3;
			scalar = first & 0x07;
		} else {
			++errors;
			++i;
			continue;
		}
		if (i + continuationCount >= length) {
			++errors;
			break;
		}
		bool valid = true;
		for (ByteCount j = 1; j <= continuationCount; ++j) {
			if ((data[i + j] & 0xc0) != 0x80) {
				valid = false;
				break;
			}
			scalar = (scalar << 6) | (data[i + j] & 0x3f);
		}
		const UInt32 minimum = continuationCount == 1 ? 0x80 : continuationCount == 2 ? 0x800 : 0x10000;
		if (!valid || scalar < minimum || scalar > 0x10ffff || (scalar >= 0xd800 && scalar <= 0xdfff)) {
			++errors;
			++i;
		} else {
			i += continuationCount + 1;
		}
	}
	return errors;
}

static ItemCount utf16Errors(const UInt8 *data, ByteCount length, bool littleEndian)
{
	ItemCount errors = length & 1;
	for (ByteCount i = 0; i + 1 < length; i += 2) {
		const UInt16 unit = littleEndian ? UInt16(data[i] | (data[i + 1] << 8)) : UInt16((data[i] << 8) | data[i + 1]);
		if (unit >= 0xd800 && unit <= 0xdbff) {
			if (i + 3 >= length) {
				++errors;
				continue;
			}
			const UInt16 low = littleEndian ? UInt16(data[i + 2] | (data[i + 3] << 8)) : UInt16((data[i + 2] << 8) | data[i + 3]);
			if (low < 0xdc00 || low > 0xdfff)
				++errors;
			else
				i += 2;
		} else if (unit >= 0xdc00 && unit <= 0xdfff) {
			++errors;
		}
	}
	return errors;
}

static void inspectEncoding(TextEncoding encoding, const UInt8 *data, ByteCount length, ItemCount &errors, ItemCount &features)
{
	errors = 0;
	features = 0;
	const TextEncodingBase base = GetTextEncodingBase(encoding);
	const TextEncodingFormat format = GetTextEncodingFormat(encoding);
	if (base == kTextEncodingUnicodeDefault && format == kUnicodeUTF8Format) {
		errors = utf8Errors(data, length);
		features = length >= 3 && data[0] == 0xef && data[1] == 0xbb && data[2] == 0xbf;
	} else if (base == kTextEncodingUnicodeDefault &&
		(format == kUnicodeUTF16Format || format == kUnicodeUTF16LEFormat || format == kUnicodeUTF16BEFormat)) {
		bool littleEndian = format == kUnicodeUTF16LEFormat;
		if (length >= 2 && data[0] == 0xff && data[1] == 0xfe) {
			littleEndian = true;
			features = 1;
		} else if (length >= 2 && data[0] == 0xfe && data[1] == 0xff) {
			littleEndian = false;
			features = 1;
		}
		errors = utf16Errors(data, length, littleEndian);
	} else if (base == 0x0600) {
		for (ByteCount i = 0; i < length; ++i)
			errors += data[i] > 0x7f;
	} else {
		UConverter *converter = createConverter(base, format);
		if (!converter)
			errors = std::numeric_limits<ItemCount>::max();
		else
			ucnv_close(converter);
	}
}

OSStatus TECSniffTextEncoding(TECSnifferObjectRef encodingSniffer, ConstTextPtr inputBuffer, ByteCount inputBufferLength,
		TextEncoding testEncodings[], ItemCount numTextEncodings, ItemCount numErrsArray[], ItemCount maxErrs,
		ItemCount numFeaturesArray[], ItemCount maxFeatures)
{
	if (!encodingSniffer || (inputBufferLength && !inputBuffer) || (numTextEncodings && (!testEncodings || !numErrsArray || !numFeaturesArray)))
		return paramErr;
	struct Result { TextEncoding encoding; ItemCount errors; ItemCount features; };
	std::vector<Result> results;
	results.reserve(numTextEncodings);
	for (ItemCount i = 0; i < numTextEncodings; ++i) {
		Result result = { testEncodings[i], 0, 0 };
		inspectEncoding(result.encoding, inputBuffer, inputBufferLength, result.errors, result.features);
		result.errors = std::min(result.errors, maxErrs);
		result.features = std::min(result.features, maxFeatures);
		results.push_back(result);
	}
	std::stable_sort(results.begin(), results.end(), [](const Result &left, const Result &right) {
		if (left.errors != right.errors)
			return left.errors < right.errors;
		return left.features > right.features;
	});
	for (ItemCount i = 0; i < numTextEncodings; ++i) {
		testEncodings[i] = results[i].encoding;
		numErrsArray[i] = results[i].errors;
		numFeaturesArray[i] = results[i].features;
	}
	return noErr;
}
