/*
 This file is part of Darling.

 Copyright (C) 2020 Lubos Dolezel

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

#import <ProtocolBuffer/PBDataReader.h>
#import <darling-stub-forwarding.h>
#import "PomletPBWire.h"

@implementation PBDataReader

- (instancetype)initWithData:(NSData*)data
{
	if (!(self = [super init])) {
		return nil;
	}

	_data = [data copy];
	_state = pomlet_pb_reader_new(_data.bytes, _data.length);
	return _state ? self : nil;
}

- (void)dealloc
{
	pomlet_pb_reader_free(_state);
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [super methodSignatureForSelector: aSelector] ?: DarlingStubMethodSignature(aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    DarlingStubForwardInvocation(self, anInvocation);
}

+ (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [super methodSignatureForSelector: aSelector] ?: DarlingStubMethodSignature(aSelector);
}

+ (void)forwardInvocation:(NSInvocation *)anInvocation
{
    DarlingStubForwardInvocation(self, anInvocation);
}

@end

// The wire format is in Rust (PomletPBWire.h).

BOOL PBReaderHasMoreData(PBDataReader* reader)
{
	return pomlet_pb_reader_has_more(reader->_state);
}

BOOL PBReaderHasError(PBDataReader* reader)
{
	return pomlet_pb_reader_has_error(reader->_state);
}

void PBReaderReadTag32AndType(PBDataReader* reader, uint32_t* tag, uint8_t* type)
{
	pomlet_pb_read_key(reader->_state, tag, type);
}

BOOL PBReaderReadBOOL(PBDataReader* reader)
{
	return pomlet_pb_read_varint(reader->_state) != 0;
}

uint32_t PBReaderReadUint32(PBDataReader* reader)
{
	return (uint32_t)pomlet_pb_read_varint(reader->_state);
}

int32_t PBReaderReadInt32(PBDataReader* reader)
{
	return (int32_t)pomlet_pb_read_varint(reader->_state);
}

uint64_t PBReaderReadUint64(PBDataReader* reader)
{
	return pomlet_pb_read_varint(reader->_state);
}

int64_t PBReaderReadInt64(PBDataReader* reader)
{
	return (int64_t)pomlet_pb_read_varint(reader->_state);
}

double PBReaderReadDouble(PBDataReader* reader)
{
	uint64_t bits = pomlet_pb_read_fixed64(reader->_state);
	double value;

	memcpy(&value, &bits, sizeof(value));
	return value;
}

NSData* PBReaderReadData(PBDataReader* reader)
{
	size_t length;
	const uint8_t* bytes = pomlet_pb_read_bytes(reader->_state, &length);

	return bytes ? [NSData dataWithBytes:bytes length:length] : nil;
}

// nil for a value that is not UTF-8.
NSString* PBReaderReadString(PBDataReader* reader)
{
	size_t length;
	const uint8_t* bytes = pomlet_pb_read_bytes(reader->_state, &length);

	return bytes ? [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding] : nil;
}

BOOL PBReaderPlaceMark(PBDataReader* reader, PBDataReaderMark* mark)
{
	size_t outer;

	if (!pomlet_pb_reader_push_limit(reader->_state, &outer)) {
		return NO;
	}

	mark->offset = outer;
	return YES;
}

void PBReaderRecallMark(PBDataReader* reader, PBDataReaderMark* mark)
{
	pomlet_pb_reader_pop_limit(reader->_state, mark->offset);
}

BOOL PBReaderSkipValueWithTag(PBDataReader* reader, uint32_t tag, uint8_t type)
{
	return pomlet_pb_reader_skip(reader->_state, tag, type);
}
