#import <AppKit/AppKit.h>
#include <stdio.h>
#include <stdlib.h>

static NSUInteger imageDeallocations;
static NSImage *trackedImage;

@interface TrackedPatternImage : NSImage
@end

@implementation TrackedPatternImage
- (void)dealloc {
    if (self == trackedImage) {
        imageDeallocations++;
    }

    [super dealloc];
}
@end

static void require(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "FAIL %s\n", message);
        exit(21);
    }
}

int main(void) {
    NSAutoreleasePool *outer = [[NSAutoreleasePool alloc] init];
    TrackedPatternImage *image = [[TrackedPatternImage alloc] initWithSize:NSMakeSize(8, 8)];
    trackedImage = image;

    NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
    NSColor *color = [NSColor colorWithPatternImage:image];
    require(NSEqualSizes([[color patternImage] size], NSMakeSize(8, 8)), "pattern image size");

    [inner drain];
    require(imageDeallocations == 0, "color pool must preserve caller-owned image");
    require(NSEqualSizes([image size], NSMakeSize(8, 8)), "caller image remains usable");
    [image release];
    require(imageDeallocations == 1, "caller image released exactly once");
    printf("PASS caller-retained image survives color pool\n");

    inner = [[NSAutoreleasePool alloc] init];
    image = [[TrackedPatternImage alloc] initWithSize:NSMakeSize(12, 6)];
    trackedImage = image;
    color = [[NSColor colorWithPatternImage:image] retain];
    [image release];
    [inner drain];

#ifdef POMLET_OWNED
    require(imageDeallocations == 1, "retained color owns image after caller release");
    require([color patternImage] == image, "retained pattern identity");
#endif
    require(NSEqualSizes([[color patternImage] size], NSMakeSize(12, 6)), "retained pattern usable");
    [color release];
#ifdef POMLET_OWNED
    require(imageDeallocations == 2, "retained color releases image exactly once");
#endif

    printf("PASS retained color owns image and final cleanup\n");

    inner = [[NSAutoreleasePool alloc] init];
    image = [[TrackedPatternImage alloc] initWithSize:NSMakeSize(4, 4)];
    trackedImage = image;
    [NSColor colorWithPatternImage:image];
    [image release];
    [inner drain];

#ifdef POMLET_OWNED
    require(imageDeallocations == 3, "unretained pattern color pool cleanup");
#endif

    printf("PASS image released before color pool drain\n");

    [outer drain];
    return 0;
}
