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

#import <WebKit/WKFindConfiguration.h>
#import "WKStubForwarding.h"

@implementation WKFindConfiguration

@synthesize backwards = _backwards;
@synthesize caseSensitive = _caseSensitive;
@synthesize wraps = _wraps;

- (instancetype)init {
    if ((self = [super init]))
        _wraps = YES;
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    WKFindConfiguration *copy = [[[self class] allocWithZone:zone] init];
    copy->_backwards = _backwards;
    copy->_caseSensitive = _caseSensitive;
    copy->_wraps = _wraps;
    return copy;
}

WK_FORWARD_UNIMPLEMENTED_SELECTORS

@end
