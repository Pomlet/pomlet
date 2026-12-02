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

#import <SecurityFoundation/_SFAESKey.h>
#import "PomletSFCrypto.h"

// An immutable AES key.
@implementation _SFAESKey {
	NSData* _keyData;
}

- (instancetype)initRandomKeyWithSpecifier:(SFAESKeySpecifier*)specifier error:(NSError**)error
{
	NSMutableData* data = [NSMutableData dataWithLength:POMLET_SF_AES256_KEY_LENGTH];
	int status = pomlet_sf_random(data.mutableBytes, data.length);
	if (status != PomletSFCryptoOK) {
		PomletSFSetError(error, status);
		return nil;
	}

	return [self initWithData:data specifier:specifier error:error];
}

- (instancetype)initWithData:(NSData*)data specifier:(SFAESKeySpecifier*)specifier error:(NSError**)error
{
	if (![specifier isKindOfClass:[SFAESKeySpecifier class]] || data.length != POMLET_SF_AES256_KEY_LENGTH) {
		PomletSFSetError(error, PomletSFCryptoBadArgument);
		return nil;
	}

	self = [super init];
	if (self) {
		_keyData = [data copy];
	}
	return self;
}

- (NSData*)keyData
{
	return _keyData;
}

- (id)copyWithZone:(NSZone*)zone
{
	return self;
}

@end
