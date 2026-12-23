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

#import <WebKit/WebFrame.h>
#import <WebKit/WebFrameView.h>
#import <WebKit/WebView.h>

@class WKWebView;

@interface WebView (Internal)
- (WKWebView *)_engine;
- (WebFrameView *)_frameView;
@end

@interface WebFrameView (Internal)
- (instancetype)_initWithFrame:(NSRect)frame webFrame:(WebFrame *)webFrame documentView:(NSView *)documentView;
- (void)_detachFromWebFrame;
@end

@interface WebFrame (Internal)
- (instancetype)_initWithName:(NSString *)name webView:(WebView *)webView;
- (void)_detachFromWebView;
@end
