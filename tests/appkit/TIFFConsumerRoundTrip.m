#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#include <assert.h>
#include <stdio.h>

typedef struct {
    NSMutableData *data;
    size_t writes;
    size_t largestWrite;
} Consumer;

static size_t putBytes(void *info, const void *bytes, size_t count)
{
    Consumer *consumer = info;
    [consumer->data appendBytes:bytes length:count];
    consumer->writes++;
    consumer->largestWrite = MAX(consumer->largestWrite, count);
    return count;
}

static unsigned char channel(NSUInteger x, NSUInteger y, unsigned component)
{
    return (x * 17 + y * 29 + component * 61) % 251;
}

int main(void)
{
    @autoreleasepool {
        const NSUInteger sizes[][3] = {
            {1, 1, 3}, {65, 37, 3}, {263, 53, 3},
            {9, 3, 4}, {263, 53, 4}
        };
        NSMutableArray *bitmaps = [NSMutableArray array];
        for (unsigned i = 0; i < sizeof(sizes) / sizeof(sizes[0]); ++i) {
            NSUInteger width = sizes[i][0], height = sizes[i][1], channels = sizes[i][2];
            NSBitmapImageRep *bitmap = [[[NSBitmapImageRep alloc]
                initWithBitmapDataPlanes:NULL pixelsWide:width pixelsHigh:height
                bitsPerSample:8 samplesPerPixel:channels hasAlpha:channels == 4
                isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
                bytesPerRow:width * channels + 7 bitsPerPixel:channels * 8] autorelease];
            assert(bitmap != nil);
            for (NSUInteger y = 0; y < height; ++y) {
                unsigned char *row = bitmap.bitmapData + y * bitmap.bytesPerRow;
                for (NSUInteger x = 0; x < width; ++x) {
                    for (unsigned c = 0; c < 3; ++c)
                        row[x * channels + c] = channel(x, y, c);
                    if (channels == 4)
                        row[x * channels + 3] = 255;
                }
            }
            [bitmaps addObject:bitmap];
        }

        Consumer consumer = {[NSMutableData data], 0, 0};
        CGDataConsumerCallbacks callbacks = {putBytes, NULL};
        CGDataConsumerRef sink = CGDataConsumerCreate(&consumer, &callbacks);
        CGImageDestinationRef destination = CGImageDestinationCreateWithDataConsumer(
            sink, CFSTR("public.tiff"), bitmaps.count, NULL);
        assert(destination != NULL);
        for (NSBitmapImageRep *bitmap in bitmaps)
            CGImageDestinationAddImage(destination, bitmap.CGImage, NULL);
        assert(CGImageDestinationFinalize(destination));
        CFRelease(destination);
        CGDataConsumerRelease(sink);

        NSData *data = [NSBitmapImageRep TIFFRepresentationOfImageRepsInArray:bitmaps];
        if (![consumer.data isEqualToData:data]) {
            const unsigned char *actual = consumer.data.bytes, *expected = data.bytes;
            NSUInteger offset = 0, limit = MIN(consumer.data.length, data.length);
            while (offset < limit && actual[offset] == expected[offset])
                offset++;
            fprintf(stderr, "TIFF destination mismatch: consumer=%lu data=%lu first=%lu\n",
                (unsigned long)consumer.data.length, (unsigned long)data.length,
                (unsigned long)offset);
            assert(0);
        }
        NSArray *decoded = [NSBitmapImageRep imageRepsWithData:consumer.data];
        assert(decoded.count == bitmaps.count);
        for (NSUInteger i = 0; i < decoded.count; ++i) {
            NSBitmapImageRep *bitmap = [decoded objectAtIndex:i];
            NSUInteger width = sizes[i][0], height = sizes[i][1];
            assert(bitmap.pixelsWide == width && bitmap.pixelsHigh == height);
            NSMutableData *pixels = [NSMutableData dataWithLength:width * height * 4];
            CGColorSpaceRef color = CGColorSpaceCreateDeviceRGB();
            CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width,
                height, 8, width * 4, color,
                kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
            assert(context != NULL);
            CGContextDrawImage(context, CGRectMake(0, 0, width, height), bitmap.CGImage);
            const unsigned char *bytes = pixels.bytes;
            for (NSUInteger y = 0; y < height; ++y) {
                for (NSUInteger x = 0; x < width; ++x) {
                    NSUInteger offset = (y * width + x) * 4;
                    for (unsigned c = 0; c < 3; ++c)
                        assert(bytes[offset + c] == channel(x, y, c));
                    assert(bytes[offset + 3] == 255);
                }
            }
            CGContextRelease(context);
            CGColorSpaceRelease(color);
        }
        printf("TIFF CONSUMER ROUND TRIP PASS RGB/RGBA padded single/multiple strips; writes=%zu largest=%zu\n",
            consumer.writes, consumer.largestWrite);
    }
    return 0;
}
