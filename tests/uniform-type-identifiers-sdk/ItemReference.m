#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <assert.h>
#include <stdio.h>

int main(void) {
    NSAutoreleasePool *pool = [NSAutoreleasePool new];
    UTType *borrowed = UTTypeItem;

    assert(borrowed != nil);
    assert([borrowed.identifier isEqualToString:@"public.item"]);
    assert([borrowed conformsToType:UTTypeItem]);

    [pool drain];

    pool = [NSAutoreleasePool new];

    assert(UTTypeItem == borrowed);
    assert([UTTypeItem.identifier isEqualToString:@"public.item"]);

    printf("UTTYPE ITEM REFERENCE PASS identifier=public.item stableIdentity=1 afterPool=1\n");
    [pool drain];

    return 0;
}
