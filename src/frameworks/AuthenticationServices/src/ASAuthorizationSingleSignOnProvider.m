/*
 This file is part of Darling.

 Copyright (C) 2022 Darling Team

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

#import <AuthenticationServices/ASAuthorizationSingleSignOnProvider.h>
#import <darling-stub-forwarding.h>

@interface ASAuthorizationSingleSignOnProvider ()
- (instancetype)_initWithIdentityProviderURL:(NSURL *)url;
@end

@implementation ASAuthorizationSingleSignOnProvider

+ (instancetype)authorizationProviderWithIdentityProviderURL:(NSURL *)url
{
    return [[[self alloc] _initWithIdentityProviderURL:url] autorelease];
}

- (instancetype)_initWithIdentityProviderURL:(NSURL *)url
{
    if ((self = [super init])) {
        _url = [url copy];
    }
    return self;
}

- (NSURL *)url
{
    return _url;
}

- (BOOL)canPerformAuthorization
{
    // Darling does not host enterprise SSO provider extensions.
    return NO;
}

- (void)dealloc
{
    [_url release];
    [super dealloc];
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [super methodSignatureForSelector: aSelector] ?: DarlingStubMethodSignature(aSelector);
}

- (void)forwardInvocation:(NSInvocation *)anInvocation
{
    DarlingStubForwardInvocation(self, anInvocation);
}

+ (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector
{
    return [super methodSignatureForSelector: aSelector] ?: DarlingStubMethodSignature(aSelector);
}

+ (void)forwardInvocation:(NSInvocation *)anInvocation
{
    DarlingStubForwardInvocation(self, anInvocation);
}

@end
