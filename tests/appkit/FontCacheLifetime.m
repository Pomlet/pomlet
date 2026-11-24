#import <AppKit/NSFont.h>
#import <Foundation/Foundation.h>
#include <pthread.h>
#include <stdio.h>

@interface NSFont (CacheLifetimeFixture)
- (instancetype)initWithName:(NSString *)name size:(CGFloat)size;
+ (void)removeFontFromCache:(NSFont *)font;
@end

static pthread_mutex_t gate = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t changed = PTHREAD_COND_INITIALIZER;
static unsigned stage;
static BOOL destroyed, cacheHit, callerLifetime;
static NSString *fontName;
static NSFont *created;

@interface CacheLifetimeFont : NSFont
@end

@implementation CacheLifetimeFont
- (void)dealloc {
    pthread_mutex_lock(&gate);
    destroyed = YES;
    pthread_mutex_unlock(&gate);
    [super dealloc];
}
@end

static void *creator(void *context) {
    @autoreleasepool {
        NSFont *font = [[[CacheLifetimeFont alloc] initWithName:fontName size:47.25] autorelease];
        pthread_mutex_lock(&gate);
        created = font;
        stage = 1;
        pthread_cond_broadcast(&changed);
        while (stage < 2)
            pthread_cond_wait(&changed, &gate);
        pthread_mutex_unlock(&gate);

        // Eviction and the creating thread's pool must not invalidate another
        // thread's ordinary autoreleased font lookup.
        [NSFont removeFontFromCache:font];
    }
    pthread_mutex_lock(&gate);
    stage = 3;
    pthread_cond_broadcast(&changed);
    pthread_mutex_unlock(&gate);
    return NULL;
}

static void *consumer(void *context) {
    @autoreleasepool {
        pthread_mutex_lock(&gate);
        while (stage < 1)
            pthread_cond_wait(&changed, &gate);
        pthread_mutex_unlock(&gate);

        NSFont *font = [NSFont fontWithName:fontName size:47.25];
        pthread_mutex_lock(&gate);
        cacheHit = font != nil && font == created;
        stage = 2;
        pthread_cond_broadcast(&changed);
        while (stage < 3)
            pthread_cond_wait(&changed, &gate);
        callerLifetime = !destroyed;
        pthread_mutex_unlock(&gate);

        // Do not message the dangling pointer in the failing baseline.
        if (callerLifetime)
            callerLifetime = [font pointSize] == 47.25;
    }
    return NULL;
}

static void *exerciseCache(void *context) {
    for (unsigned i = 0; i < 256; ++i) {
        @autoreleasepool {
            CGFloat size = 8.25 + i % 96;
            NSFont *font = [NSFont fontWithName:fontName size:size];
            if (!font || [font pointSize] != size ||
                ![[font fontName] isEqualToString:fontName])
                return (void *)1;
        }
    }
    return NULL;
}

int main(void) {
    @autoreleasepool {
        fontName = [[[NSFont fontWithName:@"Arial" size:12] fontName] copy];
        if (!fontName)
            return 3;

        pthread_t first, second;
        if (pthread_create(&first, NULL, creator, NULL) ||
            pthread_create(&second, NULL, consumer, NULL))
            return 4;
        pthread_join(first, NULL);
        pthread_join(second, NULL);

        printf("Font cache: hit=%d callerLifetime=%d releasedAfterPools=%d\n",
            cacheHit, callerLifetime, destroyed);
        if (!(cacheHit && callerLifetime && destroyed))
            return 2;

        pthread_t workers[8];
        for (unsigned i = 0; i < 8; ++i)
            if (pthread_create(&workers[i], NULL, exerciseCache, NULL))
                return 4;
        for (unsigned i = 0; i < 8; ++i) {
            void *result;
            if (pthread_join(workers[i], &result) || result)
                return 5;
        }
        puts("Font cache: 2048 concurrent lookups across 96 sizes passed");
        [fontName release];
        return 0;
    }
}
