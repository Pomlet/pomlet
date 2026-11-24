#import <UniformTypeIdentifiers/UTType.h>
#include <assert.h>
#include <stdio.h>

static unsigned parentDeallocations;
@interface RetainedParent : UTType
@end
@implementation RetainedParent
- (void)dealloc
{
    parentDeallocations++;
    [super dealloc];
}
@end

int main(void)
{
    NSAutoreleasePool *outer = [NSAutoreleasePool new];
    NSAutoreleasePool *inner = [NSAutoreleasePool new];
    NSMutableString *identifier = [NSMutableString stringWithString:@"org.oriel.child"];
    RetainedParent *parent = [RetainedParent importedTypeWithIdentifier:@"org.oriel.parent"];
    UTType *child = [[UTType importedTypeWithIdentifier:identifier conformingToType:parent] retain];
    UTType *same = [[UTType importedTypeWithIdentifier:@"ORG.ORIEL.CHILD"] retain];
    [identifier setString:@"mutated"];
    assert([child.identifier isEqualToString:@"org.oriel.child"]);
    assert([child isEqual:same] && child.hash == same.hash);
    assert([child conformsToType:parent]);
    assert([child conformsToType:child]);
    assert(![parent conformsToType:child]);
    assert([UTType importedTypeWithIdentifier:@""] == nil);
    UTType *uninitialized = [UTType new];
    assert(![uninitialized isEqual:child] && ![child isEqual:uninitialized]);
    assert([uninitialized isEqual:uninitialized]);
    [uninitialized release];
    [inner drain];

    assert(parentDeallocations == 0);
    assert([child.identifier isEqualToString:@"org.oriel.child"]);
    UTType *lookup = [UTType importedTypeWithIdentifier:@"ORG.ORIEL.PARENT"];
    assert([child conformsToType:lookup]);
    [child release];
    assert(parentDeallocations == 1);
    [same release];
    [outer drain];
    fprintf(stderr, "UTTYPE PREREQUISITE OWNERSHIP PASS copy+case+hash+parent+lifetime\n");
    return 0;
}
