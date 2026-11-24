#import <AppKit/AppKit.h>
#include <stdio.h>

@interface ImageActivationCell : NSButtonCell {
@public
    unsigned imageDraws, titleDraws;
}
@end

@implementation ImageActivationCell
- (void)drawImage:(NSImage *)image withFrame:(NSRect)frame inView:(NSView *)view {
    imageDraws++;
}
- (NSRect)drawTitle:(NSAttributedString *)title withFrame:(NSRect)frame inView:(NSView *)view {
    titleDraws++;
    return frame;
}
@end

@interface ImageActivationButton : NSButton {
@public
    unsigned invalidations;
}
@end

@implementation ImageActivationButton
- (void)invalidateIntrinsicContentSize {
    invalidations++;
    [super invalidateIntrinsicContentSize];
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSImage *image = [[[NSImage alloc] initWithSize:NSMakeSize(8, 8)] autorelease];
        ImageActivationCell *cell = [[[ImageActivationCell alloc] initTextCell:@"Visible title"] autorelease];
        [cell setImage:image];
        BOOL activates = cell.imagePosition == NSImageOnly && cell.image == image;
        BOOL titlePreserved = [cell.title isEqualToString:@"Visible title"];
        NSButton *button = [[[NSButton alloc] initWithFrame:NSMakeRect(0, 0, 80, 30)] autorelease];
        button.cell = cell;
        NSImage *canvas = [[[NSImage alloc] initWithSize:NSMakeSize(80, 30)] autorelease];
        [canvas lockFocus];
        [cell drawInteriorWithFrame:button.bounds inView:button];
        [canvas unlockFocus];
        BOOL drawsImageOnly = cell->imageDraws == 1 && cell->titleDraws == 0;

        BOOL explicitModes = YES;
        for (NSInteger position = NSImageOnly; position <= NSImageTrailing; ++position) {
            cell.imagePosition = position;
            [cell setImage:nil];
            [cell setImage:image];
            explicitModes &= cell.imagePosition == position;
        }
        NSButtonCell *text = [[[NSButtonCell alloc] initTextCell:@"Text"] autorelease];
        [text setImage:nil];
        BOOL nilPreservesText = text.imagePosition == NSNoImage && [text.title isEqualToString:@"Text"];
        ImageActivationButton *direct = [[[ImageActivationButton alloc]
            initWithFrame:NSMakeRect(0, 0, 80, 30)] autorelease];
        direct.title = @"A much longer title";
        // Associate the cell with the view through the normal drawing path.
        [canvas lockFocus];
        [direct.cell drawWithFrame:direct.bounds inView:direct];
        [canvas unlockFocus];
        NSSize before = direct.intrinsicContentSize;
        direct->invalidations = 0;
        [direct.cell setImage:image];
        NSSize after = direct.intrinsicContentSize;
        BOOL layoutUpdates = direct->invalidations > 0 && after.width < before.width;
        printf("Button image: activates=%d drawsImageOnly=%d titlePreserved=%d explicitModes=%d nilPreservesText=%d layoutUpdates=%d\n",
            activates, drawsImageOnly, titlePreserved, explicitModes, nilPreservesText, layoutUpdates);
        return activates && drawsImageOnly && titlePreserved && explicitModes && nilPreservesText && layoutUpdates ? 0 : 1;
    }
}
