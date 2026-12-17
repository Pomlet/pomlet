// CarbonCore calls: FSIsAliasFile (the alias flag comes from the Finder flags' kIsAlias, the folder
// flag from the node), FSMoveObject (moves into a directory, keeping the name, dupFNErr when the
// name is taken), FSCatalogSearch with a flat iterator (errFSIteratorNotSupported, as the search
// needs a subtree iterator), TickCount (sixtieths of a second), CSCopyMachineName and
// IsValidIconRef for NULL.
#include <CoreServices/CoreServices.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"

static int g_failures = 0;

#define CHECK(cond) do { if (!(cond)) { printf("FAIL %d: %s\n", __LINE__, #cond); g_failures++; } } while (0)
#define CHECK_ERR(expr, expected) do { OSStatus e_ = (expr); if (e_ != (expected)) { printf("FAIL %d: %s returned %d, expected %d\n", __LINE__, #expr, (int) e_, (int) (expected)); g_failures++; } } while (0)

static char g_root[PATH_MAX];

static void make_ref(const char* name, FSRef* ref)
{
	char path[PATH_MAX];
	snprintf(path, sizeof(path), "%s/%s", g_root, name);
	CHECK_ERR(FSPathMakeRef((const UInt8*) path, ref, NULL), noErr);
}

static void touch(const char* name)
{
	char path[PATH_MAX];
	snprintf(path, sizeof(path), "%s/%s", g_root, name);
	FILE* f = fopen(path, "w");
	CHECK(f != NULL);
	if (f)
		fclose(f);
}

static void test_is_alias_file(void)
{
	char path[PATH_MAX];
	FSRef ref;
	Boolean alias = true, folder = true;

	touch("plain");
	make_ref("plain", &ref);
	CHECK_ERR(FSIsAliasFile(&ref, &alias, &folder), noErr);
	CHECK(!alias && !folder);

	touch("alias");
	snprintf(path, sizeof(path), "%s/alias", g_root);
	uint8_t finderInfo[32] = { 'a', 'l', 'i', 's', 'M', 'A', 'C', 'S', 0x80, 0x00 };
	CHECK(setxattr(path, "com.apple.FinderInfo", finderInfo, sizeof(finderInfo), 0, 0) == 0);
	make_ref("alias", &ref);
	CHECK_ERR(FSIsAliasFile(&ref, &alias, &folder), noErr);
	CHECK(alias && !folder);

	snprintf(path, sizeof(path), "%s/dir", g_root);
	mkdir(path, 0755);
	make_ref("dir", &ref);
	alias = true;
	CHECK_ERR(FSIsAliasFile(&ref, &alias, &folder), noErr);
	CHECK(!alias && folder);

	CHECK_ERR(FSIsAliasFile(NULL, &alias, &folder), paramErr);
	CHECK_ERR(FSIsAliasFile(&ref, NULL, &folder), paramErr);
}

static void test_move_object(void)
{
	char path[PATH_MAX];
	FSRef file, dir, moved;
	struct stat st;

	touch("moving");
	make_ref("moving", &file);
	make_ref("dir", &dir);
	CHECK_ERR(FSMoveObject(&file, &dir, &moved), noErr);
	snprintf(path, sizeof(path), "%s/dir/moving", g_root);
	CHECK(stat(path, &st) == 0);
	char movedPath[PATH_MAX];
	CHECK_ERR(FSRefMakePath(&moved, (UInt8*) movedPath, sizeof(movedPath)), noErr);
	CHECK(strcmp(movedPath, path) == 0);

	touch("moving");
	make_ref("moving", &file);
	CHECK_ERR(FSMoveObject(&file, &dir, NULL), dupFNErr);
	snprintf(path, sizeof(path), "%s/moving", g_root);
	CHECK(stat(path, &st) == 0);
}

static void test_catalog_search(void)
{
	FSRef root;
	FSIterator it;
	FSSearchParams params;
	ItemCount actual = 99;

	memset(&params, 0, sizeof(params));
	make_ref("dir", &root);
	CHECK_ERR(FSOpenIterator(&root, kFSIterateFlat, &it), noErr);
	CHECK_ERR(FSCatalogSearch(it, &params, 8, &actual, NULL, kFSCatInfoNone, NULL, NULL, NULL, NULL), errFSIteratorNotSupported);
	CHECK(actual == 0);
	CHECK_ERR(FSCatalogSearch(it, NULL, 8, &actual, NULL, kFSCatInfoNone, NULL, NULL, NULL, NULL), paramErr);
	CHECK_ERR(FSCloseIterator(it), noErr);
}

static void test_ticks_and_names(void)
{
	UInt32 before = TickCount();
	usleep(500000);
	UInt32 elapsed = TickCount() - before;
	CHECK(elapsed >= 25 && elapsed <= 60);

	CFStringRef name = CSCopyMachineName();
	CHECK(name != NULL && CFStringGetLength(name) > 0);
	if (name)
		CFRelease(name);

	CHECK(!IsValidIconRef(NULL));
}

int main(void)
{
	strcpy(g_root, "/tmp/carboncore_XXXXXX");
	if (!mkdtemp(g_root)) {
		printf("FAIL: mkdtemp\n");
		return 1;
	}
	char resolved[PATH_MAX];
	if (realpath(g_root, resolved))
		strcpy(g_root, resolved);

	test_is_alias_file();
	test_move_object();
	test_catalog_search();
	test_ticks_and_names();

	char cmd[PATH_MAX + 16];
	snprintf(cmd, sizeof(cmd), "rm -rf '%s'", g_root);
	system(cmd);

	printf("%s\n", g_failures ? "FAIL" : "PASS");
	return g_failures != 0;
}
