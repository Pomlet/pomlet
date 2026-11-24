/*
 This file is part of Darling.

 Copyright (C) 2017 Lubos Dolezel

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

#import <WebKit/WKWebViewConfiguration.h>

#include "WKNativeTransport.h"

@implementation WKWebViewConfiguration

@synthesize applicationNameForUserAgent = _applicationNameForUserAgent;
@synthesize processPool = _processPool;
@synthesize preferences = _preferences;
@synthesize userContentController = _userContentController;
@synthesize suppressesIncrementalRendering = _suppressesIncrementalRendering;
@synthesize allowsAirPlayForMediaPlayback = _allowsAirPlayForMediaPlayback;
@synthesize mediaTypesRequiringUserActionForPlayback = _mediaTypesRequiringUserActionForPlayback;
@synthesize limitsNavigationsToAppBoundDomains = _limitsNavigationsToAppBoundDomains;

- (instancetype)init {
    if ((self = [super init])) {
        _processPool = [[WKProcessPool alloc] init];
        _preferences = [[WKPreferences alloc] init];
        _userContentController = [[WKUserContentController alloc] init];
        _defaultWebpagePreferences = [[WKWebpagePreferences alloc] init];
        _websiteDataStore = [[WKWebsiteDataStore defaultDataStore] retain];
        _schemeHandlers = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_processPool release];
    [_preferences release];
    [_userContentController release];
    [_schemeHandlers release];
    [_applicationNameForUserAgent release];
    [_defaultWebpagePreferences release];
    [_websiteDataStore release];
    [super dealloc];
}

- (WKWebpagePreferences *)defaultWebpagePreferences {
    return _defaultWebpagePreferences;
}

- (void)setDefaultWebpagePreferences:(WKWebpagePreferences *)preferences {
    WKWebpagePreferences *copy = preferences ? [preferences copy] : [[WKWebpagePreferences alloc] init];
    [_defaultWebpagePreferences release];
    _defaultWebpagePreferences = copy;
}

// A copy refers to the same process pool, preferences, content controller and data store.
- (id)copyWithZone:(NSZone *)zone {
    WKWebViewConfiguration *copy = [[[self class] allocWithZone:zone] init];
    copy.processPool = _processPool;
    copy.preferences = _preferences;
    copy.userContentController = _userContentController;
    copy.applicationNameForUserAgent = _applicationNameForUserAgent;
    copy.defaultWebpagePreferences = _defaultWebpagePreferences;
    copy.websiteDataStore = _websiteDataStore;
    copy.suppressesIncrementalRendering = _suppressesIncrementalRendering;
    copy.allowsAirPlayForMediaPlayback = _allowsAirPlayForMediaPlayback;
    copy.mediaTypesRequiringUserActionForPlayback = _mediaTypesRequiringUserActionForPlayback;
    copy.limitsNavigationsToAppBoundDomains = _limitsNavigationsToAppBoundDomains;
    [copy->_schemeHandlers addEntriesFromDictionary:_schemeHandlers];
    return copy;
}

- (void)setURLSchemeHandler:(id <WKURLSchemeHandler>)urlSchemeHandler forURLScheme:(NSString *)urlScheme {
    NSString *scheme = [urlScheme lowercaseString];
    if (urlSchemeHandler)
        [_schemeHandlers setObject:urlSchemeHandler forKey:scheme];
    else
        [_schemeHandlers removeObjectForKey:scheme];
}

- (id <WKURLSchemeHandler>)urlSchemeHandlerForURLScheme:(NSString *)urlScheme {
    return [_schemeHandlers objectForKey:[urlScheme lowercaseString]];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        self.applicationNameForUserAgent = [coder decodeObjectForKey:@"WKApplicationNameForUserAgent"];
        self.defaultWebpagePreferences = [coder decodeObjectForKey:@"WKDefaultWebpagePreferences"];
        if ([coder containsValueForKey:@"WKWebsiteDataStore"])
            self.websiteDataStore = [coder decodeObjectOfClass:[WKWebsiteDataStore class] forKey:@"WKWebsiteDataStore"];
    }
    return self;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_applicationNameForUserAgent forKey:@"WKApplicationNameForUserAgent"];
    [coder encodeObject:_defaultWebpagePreferences forKey:@"WKDefaultWebpagePreferences"];
    [coder encodeObject:_websiteDataStore forKey:@"WKWebsiteDataStore"];
}

- (WKWebsiteDataStore *)websiteDataStore {
    return _websiteDataStore;
}

- (void)setWebsiteDataStore:(WKWebsiteDataStore *)store {
    WKWebsiteDataStore *replacement = [(store ?: [WKWebsiteDataStore defaultDataStore]) retain];
    [_websiteDataStore release];
    _websiteDataStore = replacement;
}

- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    return [super methodSignatureForSelector:aSelector] ?:
        [NSMethodSignature signatureWithObjCTypes: "v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    WKNativeLogInvocation(self, anInvocation);
    NSLog(@"Stub called: %@ in %@", NSStringFromSelector([anInvocation selector]), [self class]);
}

@end
