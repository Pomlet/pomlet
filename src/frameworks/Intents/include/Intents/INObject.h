/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Developers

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

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

API_AVAILABLE(macos(10.12))
@interface INObject : NSObject <NSCopying, NSSecureCoding>

- (instancetype)initWithIdentifier:(nullable NSString *)identifier displayString:(NSString *)displayString pronunciationHint:(nullable NSString *)pronunciationHint NS_DESIGNATED_INITIALIZER NS_SWIFT_NAME(init(identifier:display:pronunciationHint:));
- (instancetype)initWithIdentifier:(nullable NSString *)identifier displayString:(NSString *)displayString NS_SWIFT_NAME(init(identifier:display:));

@property (readonly, copy, nullable, NS_NONATOMIC_IOSONLY) NSString *identifier;
@property (readonly, copy, NS_NONATOMIC_IOSONLY) NSString *displayString;
@property (readonly, copy, nullable, NS_NONATOMIC_IOSONLY) NSString *pronunciationHint;
@property (readwrite, copy, nullable, NS_NONATOMIC_IOSONLY) NSString *subtitleString;

// INSpeakable
@property (readonly, copy, NS_NONATOMIC_IOSONLY) NSString *spokenPhrase;
@property (readonly, copy, nullable, NS_NONATOMIC_IOSONLY) NSString *vocabularyIdentifier;

@end

NS_ASSUME_NONNULL_END
