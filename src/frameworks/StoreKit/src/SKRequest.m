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

#import <StoreKit/SKRequest.h>
#import <StoreKit/StoreKit.h>
#import <objc/runtime.h>

enum {
    SKRequestIdle,
    SKRequestPending,
    SKRequestFinished,
    SKRequestCancelled,
};

@implementation SKRequest

- (id<SKRequestDelegate>)delegate
{
    return objc_loadWeak(&_delegate);
}

- (void)setDelegate:(id<SKRequestDelegate>)delegate
{
    objc_storeWeak(&_delegate, delegate);
}

- (void)dealloc
{
    objc_storeWeak(&_delegate, nil);
    [super dealloc];
}

- (void)start
{
    @synchronized(self) {
        if (_state != SKRequestIdle)
            return;

        _state = SKRequestPending;
    }

    [self performSelectorOnMainThread:@selector(_failUnavailable)
                          withObject:nil waitUntilDone:NO];
}

- (void)cancel
{
    @synchronized(self) {
        _state = SKRequestCancelled;
    }
}

- (void)_failUnavailable
{
    @synchronized(self) {
        if (_state != SKRequestPending)
            return;

        _state = SKRequestFinished;
    }

    // No App Store transport is available. Report failure through the public
    // request contract instead of manufacturing products or a successful reply.
    id<SKRequestDelegate> delegate = [objc_loadWeak(&_delegate) retain];
    if ([delegate respondsToSelector:@selector(request:didFailWithError:)]) {
        NSError *error = [NSError errorWithDomain:SKErrorDomain code:0
            userInfo:@{NSLocalizedDescriptionKey:
                @"App Store requests are unavailable on this platform."}];
        [delegate request:self didFailWithError:error];
    }
    [delegate release];
}

@end
