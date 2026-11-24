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

#include <stdint.h>
#include <AppKit/NSView.h>
#import <WebKit/WKWebViewConfiguration.h>
#import <WebKit/WKNavigationDelegate.h>
#import <WebKit/WKUIDelegate.h>
#import <WebKit/WKNavigation.h>

@interface WKWebView : NSView {
    WKWebViewConfiguration *_configuration;
    id _navigationDelegate;
    id _UIDelegate;
    id _nativeBridge, _nativeSubwindow, _nativeWindow;
    NSData *_pendingLoad;
    NSUInteger _pendingOpcode;
    WKNavigation *_navigation;
    uint32_t _navigationSerial;
    BOOL _navigationCommitted, _navigationFailed;
    NSURL *_URL;
    BOOL _loading;
    double _estimatedProgress;
}

- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration;
@property(nonatomic, readonly, copy) WKWebViewConfiguration *configuration;

@property(nonatomic, weak) id<WKNavigationDelegate> navigationDelegate;
@property(nonatomic, weak) id<WKUIDelegate> UIDelegate;
@property(nonatomic, readonly, copy) NSURL *URL;
@property(nonatomic, readonly, getter=isLoading) BOOL loading;
@property(nonatomic, readonly) double estimatedProgress;
- (WKNavigation *)loadRequest:(NSURLRequest *)request;
- (WKNavigation *)loadHTMLString:(NSString *)string baseURL:(NSURL *)baseURL;

@end
