/*
 This file is part of Darling.

 Copyright (C) 2026 Darling developers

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

#import <CallKit/CXCall.h>

// CallKit is iOS API that macOS apps can link; Darling has no telephony, so no call ever exists and
// this class is never instantiated.
@implementation CXCall

- (NSUUID *)UUID { return nil; }
- (BOOL)isOutgoing { return NO; }
- (BOOL)isOnHold { return NO; }
- (BOOL)hasConnected { return NO; }
- (BOOL)hasEnded { return YES; }

- (BOOL)isEqualToCall:(CXCall *)call
{
    return self == call;
}

@end
