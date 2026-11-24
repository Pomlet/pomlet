#import <AppKit/NSDocumentController.h>
#import <Foundation/NSDictionary.h>

struct OrielFileOpenOperation {
    void *value;
    void *owner;

    OrielFileOpenOperation() : value(nullptr), owner(nullptr) {}
    OrielFileOpenOperation(const OrielFileOpenOperation &other)
        : value(other.value), owner(other.owner) {}
    ~OrielFileOpenOperation() {}
};

static id orielPendingDocument;
static NSMutableDictionary *orielCustomOpenSettings;

@interface NSDocumentController (OrielOfficeCompatibility)
- (OrielFileOpenOperation)fileOpenUserOperation;
- (id)customOpenSettingForURL:(NSURL *)url key:(NSString *)key;
- (NSDictionary *)customOpenSettings;
- (void)resetCustomOpenSettingsForURL:(NSURL *)url;
- (void)setCustomOpenSetting:(id)value key:(NSString *)key forUrl:(NSURL *)url;
- (id)pendingDocument;
- (void)setPendingDocument:(id)document;
@end

@implementation NSDocumentController (OrielOfficeCompatibility)
- (OrielFileOpenOperation)fileOpenUserOperation {
    return OrielFileOpenOperation();
}

- (id)customOpenSettingForURL:(NSURL *)url key:(NSString *)key {
    if (url == nil || key == nil)
        return nil;

    return [[orielCustomOpenSettings objectForKey:url] objectForKey:key];
}

- (NSDictionary *)customOpenSettings {
    return orielCustomOpenSettings ?: [NSDictionary dictionary];
}

- (void)resetCustomOpenSettingsForURL:(NSURL *)url {
    if (url == nil)
        return;

    [orielCustomOpenSettings removeObjectForKey:url];
}

- (void)setCustomOpenSetting:(id)value key:(NSString *)key forUrl:(NSURL *)url {
    if (url == nil || key == nil)
        return;

    if (orielCustomOpenSettings == nil)
        orielCustomOpenSettings = [[NSMutableDictionary alloc] init];

    NSMutableDictionary *settings = [orielCustomOpenSettings objectForKey:url];
    if (settings == nil && value != nil) {
        settings = [NSMutableDictionary dictionary];
        [orielCustomOpenSettings setObject:settings forKey:url];
    }

    if (value != nil)
        [settings setObject:value forKey:key];
    else
        [settings removeObjectForKey:key];

    if ([settings count] == 0)
        [orielCustomOpenSettings removeObjectForKey:url];
}

- (id)pendingDocument {
    return orielPendingDocument;
}

- (void)setPendingDocument:(id)document {
    if (document != orielPendingDocument) {
        id previous = orielPendingDocument;
        orielPendingDocument = [document retain];
        [previous release];
    }
}
@end
