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

#import <WebKit/WKWebView.h>
#import "WebViewInternal.h"
#import "WKStubForwarding.h"

// A web view has a single frame, whose loads go to the web view's WKWebView. Pages loaded
// there do not appear as child frames.
@implementation WebFrame {
    NSString *_name;
    __unsafe_unretained WebView *_webView;
}

WK_FORWARD_UNIMPLEMENTED_SELECTORS

- (instancetype)_initWithName:(NSString *)name webView:(WebView *)webView {
    if ((self = [super init])) {
        _name = [name copy];
        _webView = webView;
    }
    return self;
}

- (void)_detachFromWebView {
    _webView = nil;
}

- (NSString *)name {
    return _name;
}

- (WebView *)webView {
    return _webView;
}

- (WebFrameView *)frameView {
    return [_webView _frameView];
}

- (WebFrame *)parentFrame {
    return nil;
}

- (NSArray *)childFrames {
    return @[];
}

- (WebFrame *)findFrameNamed:(NSString *)name {
    if ([name isEqualToString:@"_self"] || [name isEqualToString:@"_current"] ||
        [name isEqualToString:@"_parent"] || [name isEqualToString:@"_top"] || [name isEqualToString:_name])
        return self;

    return nil;
}

- (void)loadRequest:(NSURLRequest *)request {
    [[_webView _engine] loadRequest:request];
}

- (void)loadData:(NSData *)data MIMEType:(NSString *)MIMEType textEncodingName:(NSString *)encodingName baseURL:(NSURL *)URL {
    [[_webView _engine] loadData:data MIMEType:MIMEType characterEncodingName:encodingName baseURL:URL];
}

- (void)loadHTMLString:(NSString *)string baseURL:(NSURL *)URL {
    [[_webView _engine] loadHTMLString:string baseURL:URL];
}

- (void)stopLoading {
    [[_webView _engine] stopLoading];
}

- (void)reload {
    [[_webView _engine] reload];
}

- (void)reloadFromOrigin {
    [[_webView _engine] reloadFromOrigin];
}

@end
