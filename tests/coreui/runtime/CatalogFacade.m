#import "PomletAssetCatalog.h"
#import <dispatch/dispatch.h>

#include <assert.h>
#include <stdio.h>
#include <unistd.h>

static NSString* readName(NSString* path)
{
    NSData* bytes = [NSData dataWithContentsOfFile:path];
    assert(bytes && [bytes length] && [bytes length] <= 1024);
    NSString* name = [[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding] autorelease];
    assert(name);
    return name;
}

int main(int argc, const char** argv)
{
    assert(argc == 3);
    NSAutoreleasePool* pool = [NSAutoreleasePool new];
    NSURL* source = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
    NSString* name = readName([NSString stringWithUTF8String:argv[2]]);
    NSError* error = nil;
    PomletAssetCatalog* catalog = [[PomletAssetCatalog catalogAtURL:source error:&error] retain];
    assert(catalog && !error && [catalog matchesFileAtURL:source]);

    PomletCatalogRepresentation* one = [catalog representationNamed:name scaleHundredths:100 error:&error];
    assert(one && !error && one.scale == 1);
    assert(one.pointSize.width == CGImageGetWidth(one.image));
    assert(one.pointSize.height == CGImageGetHeight(one.image));
    assert(CGImageGetDataProvider(one.image));
    CGImageRef retained = CGImageRetain(one.image);
    CFDataRef expected = CGDataProviderCopyData(CGImageGetDataProvider(retained));
    assert(expected && CFDataGetLength(expected) > 0);

    PomletCatalogRepresentation* two = [catalog representationNamed:name scaleHundredths:200 error:&error];
    if (two) {
        assert(!error && two.scale == 2);
        assert(two.pointSize.width == one.pointSize.width && two.pointSize.height == one.pointSize.height);
        assert(CGImageGetWidth(two.image) == 2 * CGImageGetWidth(one.image));
    } else {
        assert([error.domain isEqualToString:PomletAssetCatalogErrorDomain]);
        assert(error.code == PomletAssetCatalogUnsupported || error.code == PomletAssetCatalogNotFound);
    }

    error = nil;
    assert(![catalog representationNamed:@"pomlet-catalog-missing-resource" scaleHundredths:100 error:&error]);
    assert([error.domain isEqualToString:PomletAssetCatalogErrorDomain] && error.code == PomletAssetCatalogNotFound);
    error = nil;
    assert(![catalog representationNamed:nil scaleHundredths:100 error:&error]);
    assert(error.code == PomletAssetCatalogInvalidArgument);

    dispatch_apply(4, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^(size_t index) {
        (void)index;
        NSAutoreleasePool* inner = [NSAutoreleasePool new];
        NSError* localError = nil;
        PomletCatalogRepresentation* repeated = [catalog representationNamed:name scaleHundredths:100 error:&localError];
        assert(repeated && !localError);
        CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(repeated.image));
        assert(data && CFEqual(data, expected));
        CFRelease(data);
        [inner drain];
    });

    NSString* temporary = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [[NSProcessInfo processInfo] globallyUniqueString]];
    NSURL* copiedURL = [NSURL fileURLWithPath:temporary];
    NSData* archive = [NSData dataWithContentsOfURL:source];
    assert(archive && [archive writeToURL:copiedURL atomically:YES]);
    PomletAssetCatalog* copy = [PomletAssetCatalog catalogAtURL:copiedURL error:&error];
    assert(copy && [copy matchesFileAtURL:copiedURL]);
    assert([archive writeToURL:copiedURL atomically:YES]);
    assert(![copy matchesFileAtURL:copiedURL]);
    PomletAssetCatalog* replaced = [PomletAssetCatalog catalogAtURL:copiedURL error:&error];
    assert(replaced && [replaced matchesFileAtURL:copiedURL]);

    NSData* malformed = [NSData dataWithBytes:"not-car" length:7];
    assert([malformed writeToURL:copiedURL atomically:YES]);
    error = nil;
    assert(![PomletAssetCatalog catalogAtURL:copiedURL error:&error]);
    assert([error.domain isEqualToString:PomletAssetCatalogErrorDomain] && error.code == PomletAssetCatalogNotCatalog);
    assert(unlink([[copiedURL path] fileSystemRepresentation]) == 0);

    [catalog release];
    [pool drain];
    CFDataRef survived = CGDataProviderCopyData(CGImageGetDataProvider(retained));
    assert(survived && CFEqual(expected, survived));
    CFRelease(survived);
    CFRelease(expected);
    CGImageRelease(retained);

    puts("CATALOG FACADE PASS exact-scale errors concurrent-owned-crops fingerprint replacement pool-survival");
    return 0;
}
