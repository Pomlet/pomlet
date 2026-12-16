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

#import <WebKit/WKNavigationAction.h>
#import <WebKit/WKFrameInfo.h>

@interface WKFrameInfo (Navigation)
- (instancetype)_initWithWebView:(WKWebView *)webView request:(NSURLRequest *)request mainFrame:(BOOL)mainFrame;
@end

@implementation WKNavigationAction
- (instancetype)_initWithRequest:(NSURLRequest *)request type:(WKNavigationType)type {
    if ((self = [super init])) {
        _request = [request copy];
        _navigationType = type;
    }
    return self;
}
- (void)_setWebView:(WKWebView *)webView {
    [_frame release];
    // The helper forwards only navigations of existing frames and cannot tell
    // subframes apart, so both frames are reported as the main frame.
    _frame = [[WKFrameInfo alloc] _initWithWebView:webView request:_request mainFrame:YES];
}

- (NSURLRequest *)request { return _request; }
- (WKNavigationType)navigationType { return _navigationType; }
- (WKFrameInfo *)sourceFrame { return _frame; }
- (WKFrameInfo *)targetFrame { return _frame; }
- (NSEventModifierFlags)modifierFlags { return 0; }
- (NSInteger)buttonNumber { return 0; }
- (BOOL)shouldPerformDownload { return NO; }

- (void)dealloc {
    [_request release];
    [_frame release];
    [super dealloc];
}
@end
