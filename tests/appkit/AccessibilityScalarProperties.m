#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>

// The build SDK does not declare these NSAccessibility properties.
enum { OrientationUnknown = 0, OrientationVertical = 1, OrientationHorizontal = 2 };
enum { SortDescending = 2, UnitsCentimeters = 2 };

@interface NSObject (AccessibilityScalarProperties)
@property NSInteger accessibilityOrientation;
@property NSInteger accessibilitySortDirection;
@property NSInteger accessibilityUnits;
@property NSInteger accessibilityIndex;
@property NSInteger accessibilityNumberOfCharacters;
@property float accessibilityLabelValue;
@property NSPoint accessibilityActivationPoint;
@property NSRange accessibilitySelectedTextRange;
@property (getter=isAccessibilityHidden) BOOL accessibilityHidden;
@property (getter=isAccessibilityModal) BOOL accessibilityModal;
@end

@interface TextContainerElement : NSAccessibilityElement
@end

@implementation TextContainerElement
@end

int main(void)
{
    @autoreleasepool {
        TextContainerElement *element = [[TextContainerElement alloc] init];

        assert([element accessibilityOrientation] == OrientationUnknown);
        assert([element accessibilitySelectedTextRange].length == 0);
        assert(![element isAccessibilityHidden]);

        [element setAccessibilityOrientation:OrientationVertical];
        [element setAccessibilitySortDirection:SortDescending];
        [element setAccessibilityUnits:UnitsCentimeters];
        [element setAccessibilityIndex:3];
        [element setAccessibilityNumberOfCharacters:42];
        [element setAccessibilityLabelValue:1.5f];
        [element setAccessibilityActivationPoint:NSMakePoint(4, 5)];
        [element setAccessibilitySelectedTextRange:NSMakeRange(2, 7)];
        [element setAccessibilityHidden:YES];
        [element setAccessibilityModal:YES];

        assert([element accessibilityOrientation] == OrientationVertical);
        assert([element accessibilitySortDirection] == SortDescending);
        assert([element accessibilityUnits] == UnitsCentimeters);
        assert([element accessibilityIndex] == 3);
        assert([element accessibilityNumberOfCharacters] == 42);
        assert([element accessibilityLabelValue] == 1.5f);
        assert(NSEqualPoints([element accessibilityActivationPoint], NSMakePoint(4, 5)));
        assert(NSEqualRanges([element accessibilitySelectedTextRange], NSMakeRange(2, 7)));
        assert([element isAccessibilityHidden] && [element isAccessibilityModal]);

        NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 10, 10)];
        [view setAccessibilityOrientation:OrientationHorizontal];
        assert([view accessibilityOrientation] == OrientationHorizontal);

        [view release];
        [element release];
        printf("Accessibility scalar properties: PASS\n");
    }
    return 0;
}
