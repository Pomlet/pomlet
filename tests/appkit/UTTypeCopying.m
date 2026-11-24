#import <Foundation/Foundation.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <assert.h>
#include <stdio.h>

int main(void)
{
    @autoreleasepool {
        UTType *copied;
        NSUInteger originalHash;
        @autoreleasepool {
            UTType *parent = [UTType importedTypeWithIdentifier:@"public.data"];
            UTType *original = [UTType importedTypeWithIdentifier:@"org.oriel.copy-lifetime"
                conformingToType:parent];
            originalHash = original.hash;
            copied = [original copy];
            assert(copied != nil && [copied isEqual:original]);
            assert([copied conformsToProtocol:@protocol(NSCopying)]);
        }
        assert([copied.identifier isEqualToString:@"org.oriel.copy-lifetime"]);
        assert(copied.hash == originalHash);
        UTType *parent = [UTType importedTypeWithIdentifier:@"public.data"];
        assert([copied conformsToType:parent]);
        [copied release];
        UTType *word = [UTType importedTypeWithIdentifier:@"org.openxmlformats.wordprocessingml.document"];
        assert(word.localizedDescription.length != 0);
        UTType *unknown = [UTType importedTypeWithIdentifier:@"org.oriel.no-description"];
        assert(unknown.localizedDescription == nil);
        puts("UTTYPE COPYING PASS value+protocol+hash+parent+lifetime");
    }
}
