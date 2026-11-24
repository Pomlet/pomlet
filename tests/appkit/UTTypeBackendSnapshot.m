#import <Foundation/Foundation.h>
#import <fmdb/FMDatabaseQueue.h>
#include <sqlite3.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static FMDatabaseQueue *registry;
static sqlite3 *writer;

FMDatabaseQueue *getDatabaseQueue(void) { return registry; }
NSString *escape(NSString *value) {
    return [value stringByReplacingOccurrencesOfString:@"'" withString:@"''"];
}

#import "../../src/frameworks/CoreServices/src/LaunchServices/UTType.m"

// Exercise both production layers without replacing the loaded framework's class.
#define UTType OrielSnapshotUTType
#import "../../src/frameworks/UniformTypeIdentifiers/src/UTType.m"
#import "../../src/frameworks/UniformTypeIdentifiersRuntime/src/UTTypeBackend.m"

static NSUInteger reads;
static BOOL changeDuringRead;

static int observeRead(unsigned event, void *unused, void *statement, void *timing) {
    const char *sql = sqlite3_sql(statement);
    if (strncasecmp(sql, "SELECT", 6) && strncasecmp(sql, "WITH", 4))
        return 0;
    ++reads;
    if (changeDuringRead && strstr(sql, "uti_conforms")) {
        changeDuringRead = NO;
        assert(sqlite3_exec(writer,
            "UPDATE uti_conforms SET conforms_to='public.directory' WHERE uti=2",
            NULL, NULL, NULL) == SQLITE_OK);
    }
    return 0;
}

int main(void) {
    @autoreleasepool {
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [[NSProcessInfo processInfo] globallyUniqueString]];
        assert(sqlite3_open(path.UTF8String, &writer) == SQLITE_OK);
        assert(sqlite3_exec(writer,
            "PRAGMA journal_mode=WAL;"
            "CREATE TABLE uti(id INTEGER PRIMARY KEY,type_identifier TEXT COLLATE NOCASE);"
            "CREATE TABLE uti_conforms(uti INTEGER,conforms_to TEXT COLLATE NOCASE);"
            "CREATE TABLE uti_tag(uti INTEGER,tag TEXT,value TEXT);"
            "INSERT INTO uti VALUES(1,'org.oriel.snapshot'),(2,'org.oriel.bridge'),"
            "(3,'org.oriel.cycle-a'),(4,'org.oriel.cycle-b');"
            "INSERT INTO uti_conforms VALUES(1,'org.oriel.bridge'),(2,'public.image'),"
            "(3,'org.oriel.cycle-b'),(4,'org.oriel.cycle-a');"
            "INSERT INTO uti_tag VALUES(1,'public.filename-extension','oriel-fixture');",
            NULL, NULL, NULL) == SQLITE_OK);
        registry = [[FMDatabaseQueue databaseQueueWithPath:path] retain];
        assert(registry);
        UTType *data = [UTType importedTypeWithIdentifier:@"public.data"];
        // Warm bundle metadata outside the observed read.
        assert(UTTypeConformsTo(CFSTR("public.image"), CFSTR("public.data")));
        [registry inDatabase:^(FMDatabase *db) {
            sqlite3_trace_v2([db sqliteHandle], SQLITE_TRACE_PROFILE, observeRead, NULL);
        }];
        changeDuringRead = YES;
        NSObject *original = OrielUTTypeCreateForExtension(@"oriel-fixture", data);
        BOOL snapshot = original != nil && !changeDuringRead;
        [original release];
        NSObject *next = OrielUTTypeCreateForExtension(@"oriel-fixture", data);
        BOOL fresh = next == nil;
        [next release];

        UTType *unknown = [UTType importedTypeWithIdentifier:@"org.oriel.missing"];
        reads = 0;
        assert(![unknown conformsToType:data]);
        NSUInteger directReads = reads;
        reads = 0;
        assert(!OrielUTTypeConforms(unknown, data));
        NSUInteger bridgeReads = reads;
        BOOL singleTraversal = directReads > 0 && bridgeReads == directReads;
        BOOL explicitParent = OrielUTTypeConforms(
            [UTType importedTypeWithIdentifier:@"org.oriel.custom" conformingToType:data], data);
        BOOL cycle = !OrielUTTypeConforms(
            [UTType importedTypeWithIdentifier:@"org.oriel.cycle-a"], data);
        BOOL identity = OrielUTTypeConforms(data, data);
        BOOL caseInsensitive = OrielUTTypeConforms(
            [UTType importedTypeWithIdentifier:@"PUBLIC.IMAGE"], data);

        [registry inDatabase:^(FMDatabase *db) {
            sqlite3_trace_v2([db sqliteHandle], 0, NULL, NULL);
        }];
        printf("UTType backend: snapshot=%d fresh=%d singleTraversal=%d directReads=%lu bridgeReads=%lu explicitParent=%d cycle=%d identity=%d case=%d\n",
            snapshot, fresh, singleTraversal, (unsigned long)directReads,
            (unsigned long)bridgeReads, explicitParent, cycle, identity, caseInsensitive);
        [registry close];
        [registry release];
        registry = nil;
        sqlite3_close(writer);
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        return snapshot && fresh && singleTraversal && explicitParent && cycle && identity && caseInsensitive ? 0 : 1;
    }
}
