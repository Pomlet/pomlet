#define main registryRegressionMain
#import "UTTypeRegistryMetadata.m"
#undef main
#import <UniformTypeIdentifiers/UTType.h>

int main(void) {
    @autoreleasepool {
        registry = [[FMDatabaseQueue databaseQueueWithPath:@":memory:"] retain];
        [registry inDatabase:^(FMDatabase *db) {
            assert([db executeUpdate:@"CREATE TABLE uti(id INTEGER PRIMARY KEY,type_identifier TEXT COLLATE NOCASE)"]);
            assert([db executeUpdate:@"CREATE TABLE uti_conforms(uti INTEGER,conforms_to TEXT COLLATE NOCASE)"]);
        }];
        addType(@"org.pomlet.root", @[]);
        addType(@"org.pomlet.leaf", @[@"org.pomlet.root"]);
        UTType *root = [UTType importedTypeWithIdentifier:@"ORG.POMLET.ROOT"];
        UTType *leaf = [UTType importedTypeWithIdentifier:@"org.pomlet.leaf"];
        UTType *data = [UTType importedTypeWithIdentifier:@"public.data"];
        UTType *image = [UTType importedTypeWithIdentifier:@"public.image"];
        BOOL registered = [leaf conformsToType:root];
        BOOL builtin = [image conformsToType:data];
        BOOL relationship = [leaf isSubtypeOfType:root] && [root isSupertypeOfType:leaf];
        BOOL explicitParent = [[UTType importedTypeWithIdentifier:@"org.pomlet.custom" conformingToType:image]
            conformsToType:data];
        [registry inDatabase:^(FMDatabase *db) {
            assert([db executeUpdate:@"UPDATE uti_conforms SET conforms_to='public.image'"]);
        }];
        BOOL live = ![leaf conformsToType:root] && [leaf conformsToType:data];
        BOOL nilAndIdentity = ![leaf conformsToType:nil] && [leaf conformsToType:leaf] &&
            ![leaf isSubtypeOfType:leaf] && ![leaf isSupertypeOfType:leaf];
        printf("UTType objects: registered=%d builtin=%d relationship=%d explicitParent=%d live=%d nilAndIdentity=%d\n",
            registered, builtin, relationship, explicitParent, live, nilAndIdentity);
        [registry close];
        [registry release];
        registry = nil;
        return registered && builtin && relationship && explicitParent && live && nilAndIdentity ? 0 : 1;
    }
}
