#import <Foundation/Foundation.h>
#import <fmdb/FMDatabaseQueue.h>
#include <sqlite3.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

static FMDatabaseQueue *registry;
static sqlite3 *writer;
static BOOL changed;

FMDatabaseQueue *getDatabaseQueue(void) { return registry; }
NSString *escape(NSString *value) {
    return [value stringByReplacingOccurrencesOfString:@"'" withString:@"''"];
}

// Use the production traversal with a file-backed, isolated registry.
#import "../../src/frameworks/CoreServices/src/LaunchServices/UTType.m"

static int changeParent(unsigned event, void *unused, void *statement, void *timing) {
    const char *sql = sqlite3_sql(statement);
    if (strncasecmp(sql, "SELECT", 6) && strncasecmp(sql, "WITH", 4))
        return 0;
    if (!changed) {
        changed = YES;
        assert(sqlite3_exec(writer,
            "UPDATE uti_conforms SET conforms_to='public.directory' WHERE uti=1",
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
            "INSERT INTO uti VALUES(1,'org.pomlet.snapshot');"
            "INSERT INTO uti_conforms VALUES(1,'public.image');",
            NULL, NULL, NULL) == SQLITE_OK);
        registry = [[FMDatabaseQueue databaseQueueWithPath:path] retain];
        assert(registry);

        // Warm immutable bundle metadata before observing the registry read.
        CFArrayRef parents = UTTypeCopyParentIdentifiers(CFSTR("public.image"));
        assert(parents != NULL);
        CFRelease(parents);
        [registry inDatabase:^(FMDatabase *db) {
            sqlite3_trace_v2([db sqliteHandle], SQLITE_TRACE_PROFILE, changeParent, NULL);
        }];
        BOOL original = UTTypeConformsTo(CFSTR("org.pomlet.snapshot"), CFSTR("public.data"));
        BOOL next = UTTypeConformsTo(CFSTR("org.pomlet.snapshot"), CFSTR("public.data"));
        __block BOOL released = NO;
        [registry inDatabase:^(FMDatabase *db) {
            sqlite3_trace_v2([db sqliteHandle], 0, NULL, NULL);
            released = sqlite3_get_autocommit([db sqliteHandle]) != 0;
        }];
        [registry inDatabase:^(FMDatabase *db) {
            assert([db beginDeferredTransaction]);
        }];
        UTTypeConformsTo(CFSTR("org.pomlet.snapshot"), CFSTR("public.data"));
        __block BOOL preserved = NO;
        [registry inDatabase:^(FMDatabase *db) {
            preserved = sqlite3_get_autocommit([db sqliteHandle]) == 0;
            assert([db rollback]);
        }];
        printf("UTType snapshot: changed=%d original=%d next=%d released=%d callerTransaction=%d\n",
            changed, original, next, released, preserved);
        [registry close];
        [registry release];
        registry = nil;
        sqlite3_close(writer);
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        return changed && original && !next && released && preserved ? 0 : 1;
    }
}
