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

#import "WebViewInternal.h"
#import "WKStubForwarding.h"

// Shows a frame's document view, which fills it.
@implementation WebFrameView {
    __unsafe_unretained WebFrame *_webFrame;
    NSView *_documentView;
    BOOL _allowsScrolling;
}

WK_FORWARD_UNIMPLEMENTED_SELECTORS

- (instancetype)_initWithFrame:(NSRect)frame webFrame:(WebFrame *)webFrame documentView:(NSView *)documentView {
    if ((self = [super initWithFrame:frame])) {
        _webFrame = webFrame;
        _documentView = documentView;
        _allowsScrolling = YES;
        documentView.frame = self.bounds;
        documentView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        [self addSubview:documentView];
    }
    return self;
}

- (void)_detachFromWebFrame {
    _webFrame = nil;
}

- (WebFrame *)webFrame {
    return _webFrame;
}

- (NSView *)documentView {
    return _documentView;
}

- (BOOL)allowsScrolling {
    return _allowsScrolling;
}

- (void)setAllowsScrolling:(BOOL)allowsScrolling {
    _allowsScrolling = allowsScrolling;
}

@end
