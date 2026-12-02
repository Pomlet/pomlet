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

#include <Foundation/Foundation.h>

// The reader's outer limit while PBReaderPlaceMark narrows it to a submessage, or
// the start of a submessage's value in a writer.
typedef struct {
	NSUInteger offset;
} PBDataReaderMark;

@interface PBDataReader : NSObject {
@public
	NSData* _data;
	struct PomletPBReader* _state;
}

- (instancetype)initWithData:(NSData*)data;

@end

// Reads stop at the first malformed value; after it, reads return 0 or nil.
BOOL PBReaderHasMoreData(PBDataReader* reader);
BOOL PBReaderHasError(PBDataReader* reader);
void PBReaderReadTag32AndType(PBDataReader* reader, uint32_t* tag, uint8_t* type);
BOOL PBReaderReadBOOL(PBDataReader* reader);
uint32_t PBReaderReadUint32(PBDataReader* reader);
int32_t PBReaderReadInt32(PBDataReader* reader);
uint64_t PBReaderReadUint64(PBDataReader* reader);
int64_t PBReaderReadInt64(PBDataReader* reader);
double PBReaderReadDouble(PBDataReader* reader);

NSString* PBReaderReadString(PBDataReader* reader);
NSData* PBReaderReadData(PBDataReader* reader);
BOOL PBReaderPlaceMark(PBDataReader* reader, PBDataReaderMark* mark);
void PBReaderRecallMark(PBDataReader* reader, PBDataReaderMark* mark);
BOOL PBReaderSkipValueWithTag(PBDataReader* reader, uint32_t tag, uint8_t type);

// guesses
uint16_t PBReaderReadBigEndianFixed16(PBDataReader* reader);
uint32_t PBReaderReadBigEndianFixed32(PBDataReader* reader);
uint64_t PBReaderReadBigEndianFixed64(PBDataReader* reader);
void* PBReaderReadVarIntBuf(PBDataReader* reader);
