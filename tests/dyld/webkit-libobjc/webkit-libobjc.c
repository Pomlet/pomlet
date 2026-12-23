// WebKit re-exports libobjc. On macOS 27.2.1 (arm64, and x86_64 under
// Rosetta), WebKit lists /usr/lib/libobjc.A.dylib as a re-exported library,
// and dlsym on a WebKit handle finds OBJC_EHTYPE_id, objc_begin_catch,
// objc_end_catch, objc_exception_throw and objc_msgSend. Old two-level
// binaries (such as early Sparkle builds) bind these symbols to WebKit's
// ordinal; this program does the same (see build.sh) and must load.
//
// Without the re-export, dyld stops at launch with "Symbol not found:
// _OBJC_EHTYPE_id ... Expected in: .../WebKit".

#include <dlfcn.h>
#include <stdio.h>

extern char OBJC_EHTYPE_id[];
extern void objc_begin_catch(void);
extern void objc_end_catch(void);
extern void objc_exception_throw(void);
extern void objc_msgSend(void);

static int g_failures = 0;

static void check(void* webkit, void* objc, const char* name, void* bound)
{
	void* fromWebKit = dlsym(webkit, name);
	void* fromObjc = dlsym(objc, name);

	if (fromObjc == NULL || fromWebKit != fromObjc || bound != fromObjc) {
		printf("FAIL %s: bound %p, WebKit %p, libobjc %p\n", name, bound, fromWebKit, fromObjc);
		g_failures++;
	}
}

int main(void)
{
	void* webkit = dlopen("/System/Library/Frameworks/WebKit.framework/Versions/A/WebKit", RTLD_LAZY | RTLD_LOCAL);
	void* objc = dlopen("/usr/lib/libobjc.A.dylib", RTLD_LAZY | RTLD_LOCAL);

	if (webkit == NULL || objc == NULL) {
		printf("dlopen: %s\n", dlerror());
		return 1;
	}

	check(webkit, objc, "OBJC_EHTYPE_id", OBJC_EHTYPE_id);
	check(webkit, objc, "objc_begin_catch", (void*) objc_begin_catch);
	check(webkit, objc, "objc_end_catch", (void*) objc_end_catch);
	check(webkit, objc, "objc_exception_throw", (void*) objc_exception_throw);
	check(webkit, objc, "objc_msgSend", (void*) objc_msgSend);

	if (g_failures == 0)
		printf("PASS\n");

	return g_failures != 0;
}
