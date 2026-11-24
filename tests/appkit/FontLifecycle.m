#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <pthread.h>
#include <stdio.h>

enum { WorkerCount = 8, Iterations = 600 };
static CGDataProviderRef provider;
static pthread_mutex_t gate = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t ready = PTHREAD_COND_INITIALIZER;
static BOOL started;

static void *exerciseFonts(void *unused)
{
    pthread_mutex_lock(&gate);
    while (!started)
        pthread_cond_wait(&ready, &gate);
    pthread_mutex_unlock(&gate);
    for (unsigned i = 0; i < Iterations; ++i) {
        @autoreleasepool {
            CGFontRef font = (i & 1) ? CGFontCreateWithFontName(CFSTR("Arial")) :
                CGFontCreateWithDataProvider(provider);
            assert(font != NULL && CGFontGetNumberOfGlyphs(font) > 0);
            CFStringRef name = CGFontCopyPostScriptName(font);
            assert(name != NULL && CFStringGetLength(name) != 0);
            CFRelease(name);
            CGFontRelease(font);
        }
    }
    return NULL;
}

int main(int argc, const char **argv)
{
    @autoreleasepool {
        assert(argc == 2);
        NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
        assert(data.length != 0);
        provider = CGDataProviderCreateWithCFData((CFDataRef)data);
        assert(provider != NULL);
        // Initialize Objective-C classes and FreeType before concurrent ownership work.
        CGFontRef warmup = CGFontCreateWithDataProvider(provider);
        assert(warmup != NULL);
        CGFontRelease(warmup);
        warmup = CGFontCreateWithFontName(CFSTR("Arial"));
        assert(warmup != NULL);
        CGFontRelease(warmup);
        pthread_t workers[WorkerCount];
        for (unsigned i = 0; i < WorkerCount; ++i)
            assert(pthread_create(&workers[i], NULL, exerciseFonts, NULL) == 0);
        pthread_mutex_lock(&gate);
        started = YES;
        pthread_cond_broadcast(&ready);
        pthread_mutex_unlock(&gate);
        for (unsigned i = 0; i < WorkerCount; ++i)
            assert(pthread_join(workers[i], NULL) == 0);
        CGDataProviderRelease(provider);
        puts("FONT LIFECYCLE PASS 4800 concurrent memory+named-font create+name+release operations");
    }
}
