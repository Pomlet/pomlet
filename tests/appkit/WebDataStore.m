#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>

@protocol DataStoreContract <NSObject>
+ (id)defaultDataStore;
+ (id)nonPersistentDataStore;
+ (BOOL)supportsSecureCoding;
@property(nonatomic, readonly, getter=isPersistent) BOOL persistent;
@end

@protocol ConfigurationContract <NSObject, NSCopying, NSCoding>
@property(nonatomic, retain) id<DataStoreContract> websiteDataStore;
@end

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc != 2 || !dlopen(argv[1], RTLD_LAZY | RTLD_GLOBAL)) return 2;

        Class storeType = NSClassFromString(@"WKWebsiteDataStore");
        Class configurationType = NSClassFromString(@"WKWebViewConfiguration");
        if (![storeType respondsToSelector:@selector(nonPersistentDataStore)] ||
            ![storeType respondsToSelector:@selector(defaultDataStore)]) {
            puts("Web data store: constructors unavailable");
            return 1;
        }

        id<DataStoreContract> persistent = [(id<DataStoreContract>)storeType defaultDataStore];
        id<ConfigurationContract> configuration = [[configurationType alloc] init];
        BOOL defaults = persistent.isPersistent &&
            persistent == [(id<DataStoreContract>)storeType defaultDataStore] &&
            configuration.websiteDataStore == persistent;

        id<ConfigurationContract> copy = nil;
        id<DataStoreContract> originalStore = nil;
        BOOL distinct;
        @autoreleasepool {
            originalStore = [(id<DataStoreContract>)storeType nonPersistentDataStore];
            id<DataStoreContract> other = [(id<DataStoreContract>)storeType nonPersistentDataStore];
            distinct = originalStore != other && !originalStore.isPersistent && !other.isPersistent;
            configuration.websiteDataStore = originalStore;
            copy = [(id)configuration copy];
        }

        configuration.websiteDataStore = persistent;
        BOOL retained = copy.websiteDataStore == originalStore && !copy.websiteDataStore.isPersistent;
        BOOL independent = configuration.websiteDataStore == persistent;
        NSMethodSignature *getter = [(id)configuration methodSignatureForSelector:@selector(websiteDataStore)];
        NSMethodSignature *setter = [(id)configuration methodSignatureForSelector:@selector(setWebsiteDataStore:)];
        BOOL signatures = getter.methodReturnType[0] == '@' && setter.numberOfArguments == 3;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:copy];
        id<ConfigurationContract> decoded = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
#pragma clang diagnostic pop
        BOOL restored = decoded.websiteDataStore && !decoded.websiteDataStore.isPersistent;
        BOOL coding = [(id<DataStoreContract>)storeType supportsSecureCoding];

        printf("Web data store: defaults=%d distinct=%d retained=%d independent=%d signatures=%d restored=%d coding=%d\n",
               defaults, distinct, retained, independent, signatures, restored, coding);
        [copy release];
        [configuration release];
        return defaults && distinct && retained && independent && signatures && restored && coding ? 0 : 1;
    }
}
