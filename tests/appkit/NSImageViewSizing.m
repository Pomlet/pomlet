#import <AppKit/AppKit.h>
#if defined(POMLET_PRIVATE_QUERY)
#import "NSViewFittingSize.h"
#endif
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

@interface SizingImageView : NSImageView
@property BOOL recording;
@property unsigned frameSetters;
@property unsigned invalidations;
@end

@implementation SizingImageView
- (void)setFrame:(NSRect)frame {
    if (_recording)
        ++_frameSetters;
    [super setFrame:frame];
}

- (void)setFrameSize:(NSSize)size {
    if (_recording)
        ++_frameSetters;
    [super setFrameSize:size];
}

- (void)setFrameOrigin:(NSPoint)origin {
    if (_recording)
        ++_frameSetters;
    [super setFrameOrigin:origin];
}

- (void)invalidateIntrinsicContentSize {
    ++_invalidations;
    [super invalidateIntrinsicContentSize];
}
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(21);
    }
}

static NSSize fittingSize(NSView *view) {
#if defined(POMLET_PRIVATE_QUERY)
    NSSize size = NSZeroSize;
    NSError *error = nil;
    if (!NSViewCalculateFittingSize(view, &size, &error)) {
        fprintf(stderr, "FAIL private image query code=%ld\n", (long)error.code);
        exit(21);
    }
    return size;
#else
    return view.fittingSize;
#endif
}

static void checkImage(unsigned kind, unsigned style, unsigned scaling) {
    NSSize sizes[] = { NSZeroSize, NSMakeSize(23, 17), NSMakeSize(100.5, 70.25) };
    CGFloat frameWidth = scaling % 2 == 0 ? 320 : 0;
    SizingImageView *view = [[SizingImageView alloc] initWithFrame:NSMakeRect(3, 4, frameWidth, 240)];
    NSImage *image = kind == 0 ? nil : [[NSImage alloc] initWithSize:sizes[kind - 1]];
    view.image = image;
    view.imageFrameStyle = style;
    view.imageScaling = scaling;
    NSRect before = view.frame;
    view.recording = YES;

    NSSize expected = kind == 0 ? NSZeroSize : sizes[kind - 1];
    expected = NSMakeSize(ceil(expected.width), ceil(expected.height));
    NSSize metric = view.intrinsicContentSize;
    NSEdgeInsets insets = view.alignmentRectInsets;
    if (style == NSImageFrameNone) {
        require(NSEqualSizes(metric, expected), "unframed image intrinsic dimensions");
        require(insets.top == 0 && insets.left == 0 && insets.bottom == 0 && insets.right == 0,
                "unframed image alignment insets");
    } else {
        require(metric.width == NSViewNoIntrinsicMetric && metric.height == NSViewNoIntrinsicMetric,
                "framed image has no intrinsic dimensions");
        require(insets.top == 3 && insets.left == 3 && insets.bottom == 3 && insets.right == 3,
                "framed image alignment insets");
        expected = NSMakeSize(6, 6);
    }

    require(NSEqualSizes(fittingSize(view), expected), "image fitting dimensions");
    require(NSEqualSizes(fittingSize(view), expected), "repeat image fitting dimensions");
    require(NSEqualRects(before, view.frame), "image query frame immutability");
    require(view.frameSetters == 0, "image query invokes no frame setters");
    [image release];
    [view release];
}

static void checkMutations(void) {
    SizingImageView *view = [[SizingImageView alloc] initWithFrame:NSMakeRect(3, 4, 320, 240)];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(23, 17)];
    NSRect before = view.frame;
    for (unsigned operation = 0; operation < 10; ++operation) {
        view.invalidations = 0;
        switch (operation) {
        case 0:
        case 1:
        case 7:
            view.image = image;
            break;
        case 2:
        case 3:
            view.imageFrameStyle = NSImageFramePhoto;
            break;
        case 4:
            view.imageScaling = NSImageScaleNone;
            break;
        case 5:
            view.imageAlignment = NSImageAlignTopLeft;
            break;
        case 6:
            image.size = NSMakeSize(41, 29);
            break;
        case 8:
        case 9:
            view.image = nil;
            break;
        }

        unsigned expectedInvalidations = operation == 0 || operation == 2 || operation == 8 ? 1 : 0;
        require(view.invalidations == expectedInvalidations, "image mutation invalidation count");
        NSSize expected = operation < 2 ? NSMakeSize(23, 17) : NSMakeSize(6, 6);
        require(NSEqualSizes(fittingSize(view), expected), "query observes image mutation");
        require(NSEqualRects(before, view.frame), "image mutation query preserves frame");
    }
    [image release];
    [view release];
}

static unsigned factoryImagesDestroyed;

@interface FactoryImage : NSImage @end
@implementation FactoryImage
- (void)dealloc {
    factoryImagesDestroyed++;
    [super dealloc];
}
@end

static void checkFactories(void) {
    for (Class cls in @[[NSImageView class], [SizingImageView class]]) {
        for (NSValue *value in @[[NSValue valueWithSize:NSZeroSize],
                                [NSValue valueWithSize:NSMakeSize(31.5, 17.25)]]) {
            NSImage *image = [[[NSImage alloc] initWithSize:value.sizeValue] autorelease];
            NSImageView *view = [cls imageViewWithImage:image];
            require([view class] == cls && view.image == image, "factory preserves subclass and image");
            require(NSEqualRects(view.frame, NSZeroRect), "factory leaves frame unassigned");
            require(view.imageAlignment == NSImageAlignCenter &&
                    view.imageScaling == NSImageScaleProportionallyDown &&
                    view.imageFrameStyle == NSImageFrameNone && !view.editable,
                    "factory image cell defaults");
            require(view.animates && view.autoresizingMask == NSViewNotSizable &&
                    view.translatesAutoresizingMaskIntoConstraints, "factory view defaults");
            view.animates = NO;
            require(!view.animates, "animation flag clears");
            view.animates = YES;
            require(view.animates, "animation flag sets");
        }
    }

    BOOL rejected = NO;
    NSImage *missingImage = nil;
    @try {
        [NSImageView imageViewWithImage:missingImage];
    } @catch (NSException *exception) {
        rejected = [exception.name isEqualToString:NSInternalInconsistencyException];
    }
    require(rejected, "factory rejects nil image with native exception");
    @autoreleasepool {
        FactoryImage *image = [[FactoryImage alloc] initWithSize:NSMakeSize(11, 7)];
        NSImageView *view = [NSImageView imageViewWithImage:image];
        [image release];
        require(factoryImagesDestroyed == 0 && view.image != nil, "factory retains its image");
    }
    require(factoryImagesDestroyed == 1, "autoreleased factory view releases its image");
    puts("PASS image factory defaults+subclass+nil+ownership");
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        checkFactories();
        for (unsigned kind = 0; kind < 4; ++kind) {
            for (unsigned style = 0; style < 5; ++style) {
                for (unsigned scaling = 0; scaling < 4; ++scaling)
                    checkImage(kind, style, scaling);
            }
        }
        checkMutations();
        puts("PASS image sizing=80 mutations=10");
    }
    return 0;
}
