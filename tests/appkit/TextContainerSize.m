#import <AppKit/AppKit.h>
#include <assert.h>
#include <stdio.h>
@interface GeometryManager:NSLayoutManager
@property unsigned changes;
@end
@implementation GeometryManager
- (void)textContainerChangedGeometry:(NSTextContainer *)container {
    ++_changes;
    [super textContainerChangedGeometry:container];
}
@end
int main(void) {@autoreleasepool {
    [NSApplication sharedApplication];
    NSTextContainer *container=[[[NSTextContainer alloc] initWithContainerSize:NSMakeSize(160,80)] autorelease];
    GeometryManager *manager=[[[GeometryManager alloc] init] autorelease];
    [manager addTextContainer:container];
    manager.changes=0;
    assert(NSEqualSizes(container.size,container.containerSize));
    container.size=NSMakeSize(120,60);
    printf("modern size changes=%u\n",manager.changes);fflush(stdout);
    assert(NSEqualSizes(container.containerSize,NSMakeSize(120,60)));
    assert(manager.changes==1);
    container.size=NSMakeSize(120,60);
    assert(manager.changes==1);
    container.containerSize=NSMakeSize(240,100);
    assert(NSEqualSizes(container.size,NSMakeSize(240,100)) && manager.changes==2);
    puts("PASS text container size aliases preserve geometry notifications and ignore unchanged sizes");
}}
