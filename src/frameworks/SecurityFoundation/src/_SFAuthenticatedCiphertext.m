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

#import <SecurityFoundation/_SFAuthenticatedCiphertext.h>

// 
@implementation _SFAuthenticatedCiphertext

+ (BOOL)supportsSecureCoding
{
	return YES;
}

- (instancetype)initWithCiphertext:(NSData*)ciphertext authenticationCode:(NSData*)authenticationCode initializationVector:(NSData*)initializationVector
{
	if (!authenticationCode) {
		return nil;
	}

	self = [super initWithCiphertext:ciphertext initializationVector:initializationVector];
	if (self) {
		_authenticationCode = [authenticationCode copy];
	}
	return self;
}

- (instancetype)initWithCoder:(NSCoder*)coder
{
	NSData* authenticationCode = [coder decodeObjectOfClass:[NSData class] forKey:@"authenticationCode"];
	if (!authenticationCode) {
		return nil;
	}

	self = [super initWithCoder:coder];
	if (self) {
		_authenticationCode = authenticationCode;
	}
	return self;
}

- (void)encodeWithCoder:(NSCoder*)coder
{
	[super encodeWithCoder:coder];
	[coder encodeObject:_authenticationCode forKey:@"authenticationCode"];
}

@end
