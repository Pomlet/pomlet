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

#import <SecurityFoundation/_SFAuthenticatedEncryptionOperation.h>
#import <SecurityFoundation/SFCryptoServicesErrors.h>
#import "PomletSFCrypto.h"

NSString* const SFCryptoServicesErrorDomain = @"SFCryptoServicesErrorDomain";

void PomletSFSetError(NSError** error, int status)
{
	if (!error) {
		return;
	}

	NSString* description;
	switch (status) {
	case PomletSFCryptoBadArgument:
		description = @"Invalid key, data or ciphertext";
		break;
	case PomletSFCryptoNotAuthentic:
		description = @"The ciphertext failed authentication";
		break;
	default:
		description = @"The cryptographic operation failed";
		status = PomletSFCryptoFailed;
		break;
	}
	*error = [NSError errorWithDomain:SFCryptoServicesErrorDomain code:status userInfo:@{NSLocalizedDescriptionKey: description}];
}

// AES-GCM with a random 96-bit IV and a 128-bit tag, in the Rust core.
@implementation _SFAuthenticatedEncryptionOperation {
	SFAESKeySpecifier* _keySpecifier;
}

- (instancetype)init
{
	return [self initWithKeySpecifier:[[SFAESKeySpecifier alloc] initWithBitSize:SFAESKeyBitSize256]];
}

- (instancetype)initWithKeySpecifier:(SFAESKeySpecifier*)keySpecifier
{
	if (![keySpecifier isKindOfClass:[SFAESKeySpecifier class]]) {
		return nil;
	}

	self = [super init];
	if (self) {
		_keySpecifier = keySpecifier;
	}
	return self;
}

- (SFAuthenticatedCiphertext*)encrypt:(NSData*)data withKey:(SFAESKey*)key error:(NSError**)error
{
	return [self encrypt:data withKey:key additionalAuthenticatedData:nil error:error];
}

- (SFAuthenticatedCiphertext*)encrypt:(NSData*)data withKey:(SFAESKey*)key additionalAuthenticatedData:(NSData*)aad error:(NSError**)error
{
	NSData* keyData = key.keyData;
	if (!data || keyData.length != POMLET_SF_AES256_KEY_LENGTH) {
		PomletSFSetError(error, PomletSFCryptoBadArgument);
		return nil;
	}

	NSMutableData* ciphertext = [NSMutableData dataWithLength:data.length];
	NSMutableData* initializationVector = [NSMutableData dataWithLength:POMLET_SF_IV_LENGTH];
	NSMutableData* authenticationCode = [NSMutableData dataWithLength:POMLET_SF_TAG_LENGTH];
	int status = pomlet_sf_gcm_seal(keyData.bytes, keyData.length, aad.bytes, aad.length, data.bytes, data.length,
		ciphertext.mutableBytes, initializationVector.mutableBytes, authenticationCode.mutableBytes);
	if (status != PomletSFCryptoOK) {
		PomletSFSetError(error, status);
		return nil;
	}

	return [[SFAuthenticatedCiphertext alloc] initWithCiphertext:ciphertext authenticationCode:authenticationCode initializationVector:initializationVector];
}

- (NSData*)decrypt:(SFAuthenticatedCiphertext*)ciphertext withKey:(SFAESKey*)key error:(NSError**)error
{
	return [self decrypt:ciphertext withKey:key additionalAuthenticatedData:nil error:error];
}

- (NSData*)decrypt:(SFAuthenticatedCiphertext*)ciphertext withKey:(SFAESKey*)key additionalAuthenticatedData:(NSData*)aad error:(NSError**)error
{
	NSData* keyData = key.keyData;
	if (![ciphertext isKindOfClass:[SFAuthenticatedCiphertext class]] || keyData.length != POMLET_SF_AES256_KEY_LENGTH) {
		PomletSFSetError(error, PomletSFCryptoBadArgument);
		return nil;
	}

	NSData* body = ciphertext.ciphertext;
	NSData* initializationVector = ciphertext.initializationVector;
	NSData* authenticationCode = ciphertext.authenticationCode;
	NSMutableData* plaintext = [NSMutableData dataWithLength:body.length];
	int status = pomlet_sf_gcm_open(keyData.bytes, keyData.length, aad.bytes, aad.length,
		initializationVector.bytes, initializationVector.length, body.bytes, body.length,
		authenticationCode.bytes, authenticationCode.length, plaintext.mutableBytes);
	if (status != PomletSFCryptoOK) {
		PomletSFSetError(error, status);
		return nil;
	}

	return plaintext;
}

@end
