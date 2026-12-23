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


#import <WebKit/WebPreferences.h>
#import "WKStubForwarding.h"

// Preferences that share an identifier are one object, so a nib loaded twice shares them.
static NSMutableDictionary<NSString *, WebPreferences *> *registered;

@implementation WebPreferences {
    NSString *_identifier;
    NSMutableDictionary *_values;
}

WK_FORWARD_UNIMPLEMENTED_SELECTORS

+ (WebPreferences *)standardPreferences {
    static WebPreferences *standard;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        standard = [[WebPreferences alloc] initWithIdentifier:nil];
    });
    return standard;
}

- (instancetype)init {
    return [self initWithIdentifier:nil];
}

- (instancetype)initWithIdentifier:(NSString *)identifier {
    return [self _initWithIdentifier:identifier values:nil];
}

- (instancetype)_initWithIdentifier:(NSString *)identifier values:(NSDictionary *)values {
    @synchronized ([WebPreferences class]) {
        WebPreferences *existing = identifier ? registered[identifier] : nil;
        if (existing)
            return existing;

        if (!(self = [super init]))
            return nil;

        _identifier = [identifier copy];
        _values = values ? [values mutableCopy] : [NSMutableDictionary new];
        if (identifier) {
            if (!registered)
                registered = [NSMutableDictionary new];
            registered[identifier] = self;
        }
        return self;
    }
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    id identifier = [coder decodeObjectForKey:@"Identifier"];
    id values = [coder decodeObjectForKey:@"Values"];
    return [self _initWithIdentifier:[identifier isKindOfClass:[NSString class]] ? identifier : nil
                              values:[values isKindOfClass:[NSDictionary class]] ? values : nil];
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_identifier forKey:@"Identifier"];
    [coder encodeObject:_values forKey:@"Values"];
}

- (NSString *)identifier {
    return _identifier;
}

@end
