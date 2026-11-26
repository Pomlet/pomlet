/*
 This file is part of Darling.

 Copyright (C) 2019 Lubos Dolezel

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

#import <SecurityFoundation/_SFCiphertext.h>

// 
@implementation _SFCiphertext

+ (BOOL)supportsSecureCoding
{
	return YES;
}

- (instancetype)initWithCiphertext:(NSData*)ciphertext initializationVector:(NSData*)initializationVector
{
	if (!ciphertext || !initializationVector) {
		return nil;
	}

	self = [super init];
	if (self) {
		_ciphertext = [ciphertext copy];
		_initializationVector = [initializationVector copy];
	}
	return self;
}

- (instancetype)initWithCoder:(NSCoder*)coder
{
	NSData* ciphertext = [coder decodeObjectOfClass:[NSData class] forKey:@"ciphertext"];
	NSData* initializationVector = [coder decodeObjectOfClass:[NSData class] forKey:@"initializationVector"];
	if (!ciphertext || !initializationVector) {
		return nil;
	}

	self = [super init];
	if (self) {
		_ciphertext = ciphertext;
		_initializationVector = initializationVector;
	}
	return self;
}

- (void)encodeWithCoder:(NSCoder*)coder
{
	[coder encodeObject:_ciphertext forKey:@"ciphertext"];
	[coder encodeObject:_initializationVector forKey:@"initializationVector"];
}

- (id)copyWithZone:(NSZone*)zone
{
	return self;
}

@end
