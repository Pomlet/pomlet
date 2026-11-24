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

#import <CallKit/CXCallObserver.h>

// Darling has no telephony: the call list stays empty and the delegate is never called.
@implementation CXCallObserver {
    // Unretained, like macOS's weak reference; it is never messaged.
    id<CXCallObserverDelegate> _delegate;
}

- (NSArray<CXCall *> *)calls
{
    return @[];
}

- (void)setDelegate:(id<CXCallObserverDelegate>)delegate queue:(dispatch_queue_t)queue
{
    _delegate = delegate;
}

@end
