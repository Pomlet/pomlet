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

#import <ProtocolBuffer/PBDataWriter.h>
#import <ProtocolBuffer/PBCodable.h>
#import <darling-stub-forwarding.h>
#import "PomletPBWire.h"

@implementation PBDataWriter

- (instancetype)init
{
	if (!(self = [super init])) {
		return nil;
	}

	_state = pomlet_pb_writer_new();
	return _state ? self : nil;
}

- (void)dealloc
{
	pomlet_pb_writer_free(_state);
}

- (NSData*)immutableData
{
	size_t length;
	const uint8_t* bytes = pomlet_pb_writer_data(_state, &length);

	return [NSData dataWithBytes:bytes length:length];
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

// The wire format is in Rust (PomletPBWire.h). Signed varints are sign-extended to
// 64 bits and sint values zigzag-encoded, as the protobuf encoding specifies.

void PBDataWriterPlaceMark(PBDataWriter* writer, PBDataReaderMark* mark, uint32_t tag)
{
	mark->offset = pomlet_pb_writer_open(writer->_state, tag);
}

void PBDataWriterRecallMark(PBDataWriter* writer, PBDataReaderMark* mark, uint32_t tag)
{
	pomlet_pb_writer_close(writer->_state, mark->offset);
}

void PBDataWriterWriteSubmessage(PBDataWriter* writer, PBCodable* codable, uint32_t tag)
{
	PBDataReaderMark mark;

	PBDataWriterPlaceMark(writer, &mark, tag);
	[codable writeTo:writer];
	PBDataWriterRecallMark(writer, &mark, tag);
}

void PBDataWriterWriteSubgroup(PBDataWriter* writer, PBCodable* group, uint32_t tag)
{
	pomlet_pb_write_key(writer->_state, tag, PomletPBStartGroup);
	[group writeTo:writer];
	pomlet_pb_write_key(writer->_state, tag, PomletPBEndGroup);
}

void PBDataWriterWriteDataField(PBDataWriter* writer, NSData* value, uint32_t tag)
{
	pomlet_pb_write_bytes_field(writer->_state, tag, value.bytes, value.length);
}

void PBDataWriterWriteStringField(PBDataWriter* writer, NSString* string, uint32_t tag)
{
	PBDataWriterWriteDataField(writer, [string dataUsingEncoding:NSUTF8StringEncoding], tag);
}

void PBDataWriterWriteBOOLField(PBDataWriter* writer, BOOL boolean, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, boolean ? 1 : 0);
}

void PBDataWriterWriteInt32Field(PBDataWriter* writer, int32_t value, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, (uint64_t)(int64_t)value);
}

void PBDataWriterWriteInt64Field(PBDataWriter* writer, int64_t value, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, (uint64_t)value);
}

void PBDataWriterWriteUint32Field(PBDataWriter* writer, uint32_t value, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, value);
}

void PBDataWriterWriteUint64Field(PBDataWriter* writer, uint64_t value, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, value);
}

void PBDataWriterWriteSint32Field(PBDataWriter* writer, int32_t value, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, ((uint32_t)value << 1) ^ (uint32_t)(value >> 31));
}

void PBDataWriterWriteSint64Field(PBDataWriter* writer, int64_t value, uint32_t tag)
{
	pomlet_pb_write_varint_field(writer->_state, tag, ((uint64_t)value << 1) ^ (uint64_t)(value >> 63));
}

void PBDataWriterWriteFixed32Field(PBDataWriter* writer, int32_t value, uint32_t tag)
{
	pomlet_pb_write_fixed32_field(writer->_state, tag, (uint32_t)value);
}

void PBDataWriterWriteSfixed32Field(PBDataWriter* writer, int32_t value, uint32_t tag)
{
	pomlet_pb_write_fixed32_field(writer->_state, tag, (uint32_t)value);
}

void PBDataWriterWriteFixed64Field(PBDataWriter* writer, int64_t value, uint32_t tag)
{
	pomlet_pb_write_fixed64_field(writer->_state, tag, (uint64_t)value);
}

void PBDataWriterWriteSfixed64Field(PBDataWriter* writer, int64_t value, uint32_t tag)
{
	pomlet_pb_write_fixed64_field(writer->_state, tag, (uint64_t)value);
}

void PBDataWriterWriteFloatField(PBDataWriter* writer, float value, uint32_t tag)
{
	uint32_t bits;

	memcpy(&bits, &value, sizeof(bits));
	pomlet_pb_write_fixed32_field(writer->_state, tag, bits);
}

void PBDataWriterWriteDoubleField(PBDataWriter* writer, double value, uint32_t tag)
{
	uint64_t bits;

	memcpy(&bits, &value, sizeof(bits));
	pomlet_pb_write_fixed64_field(writer->_state, tag, bits);
}
