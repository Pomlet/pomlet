#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

@interface BaselineDrawingView : NSView
@property BOOL flipDrawing;
@property BOOL plain;
@property NSStringDrawingOptions options;
@property CGFloat widthLimit;
@property CGFloat heightLimit;
@property(copy) NSString *text;
@end

@implementation BaselineDrawingView
- (BOOL)isFlipped { return _flipDrawing; }
- (void)drawRect:(NSRect)dirty {
    [[NSColor whiteColor] setFill];
    NSRectFill(self.bounds);
    NSDictionary *attributes = @{NSFontAttributeName:[NSFont fontWithName:@"Courier" size:14],
                                 NSForegroundColorAttributeName:[NSColor blackColor]};
    CGFloat baseline = _flipDrawing ? 16 : 4;
    NSRect rect = NSMakeRect(2, _options ? 0 : baseline, _widthLimit, _heightLimit);
    if (_plain) {
        [_text drawWithRect:rect options:_options attributes:attributes];
    } else {
        NSAttributedString *value = [[[NSAttributedString alloc] initWithString:_text attributes:attributes] autorelease];
        [value drawWithRect:rect options:_options];
    }
}
- (void)dealloc {
    [_text release];
    [super dealloc];
}
@end

static unsigned ink(BaselineDrawingView *view) {
    NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
    unsigned pixels = 0, rows = 0;
    for (unsigned y = 0; y < 20; y++) {
        BOOL marked = NO;
        for (unsigned x = 0; x < 200; x++) {
            unsigned char *pixel = bitmap.bitmapData + y * bitmap.bytesPerRow + x * 4;
            if (pixel[0] < 230 && pixel[1] < 230 && pixel[2] < 230 && pixel[3] > 200) {
                pixels++;
                marked = YES;
            }
        }
        rows += marked;
    }
    printf("string baseline flipped=%d plain=%d options=%lu ink=%u rows=%u\n",
           view.flipDrawing, view.plain, (unsigned long)view.options, pixels, rows);
    assert(pixels > 0 && rows >= 8);
    return pixels;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        BaselineDrawingView *view = [[BaselineDrawingView alloc] initWithFrame:NSMakeRect(0, 0, 200, 20)];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:view.frame styleMask:0 backing:NSBackingStoreBuffered defer:YES];
        window.releasedWhenClosed = NO;
        window.contentView = view;
        for (unsigned flipped = 0; flipped < 2; flipped++) {
            view.flipDrawing = flipped;
            for (unsigned plain = 0; plain < 2; plain++) {
                view.plain = plain;
                view.options = 0;
                view.widthLimit = 196;
                view.heightLimit = 20;
                view.text = @"HHHHHH";
                unsigned single = ink(view);
                assert(single > 100);
                view.text = @"HHHHHH\nHHHHHH";
                assert(ink(view) == single);

                view.text = @"HHHHHH";
                view.heightLimit = 0;
                assert(ink(view) == single);
                view.widthLimit = 24;
                assert(ink(view) < single);

                view.options = NSStringDrawingUsesLineFragmentOrigin;
                view.widthLimit = 196;
                view.heightLimit = 20;
                ink(view);
            }
        }
        [window close];
        [window release];
        [view release];
        puts("STRING BASELINE PASS flipped and unflipped, plain and attributed, first line and fragment origins");
    }
}
