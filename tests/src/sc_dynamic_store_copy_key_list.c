// SCDynamicStoreCopyKeyList returns the keys matching a regular expression,
// each of which has a value, and NULL for an invalid pattern.
#include <SystemConfiguration/SystemConfiguration.h>
#include <stdio.h>

int main(void)
{
	SCDynamicStoreRef store = SCDynamicStoreCreate(NULL, CFSTR("test"), NULL, NULL);
	CFArrayRef keys, none;

	keys = SCDynamicStoreCopyKeyList(store, CFSTR("^State:/Network/Global/IPv[46]$"));
	if (keys == NULL) {
		fprintf(stderr, "no key list\n");
		return 1;
	}
	for (CFIndex i = 0; i < CFArrayGetCount(keys); i++) {
		CFPropertyListRef value = SCDynamicStoreCopyValue(store, CFArrayGetValueAtIndex(keys, i));
		if (value == NULL) {
			fprintf(stderr, "listed key %ld has no value\n", (long) i);
			return 1;
		}
		CFRelease(value);
	}

	none = SCDynamicStoreCopyKeyList(store, CFSTR("^Setup:/Nothing/Here$"));
	if (none == NULL || CFArrayGetCount(none) != 0) {
		fprintf(stderr, "expected an empty list for an unmatched pattern\n");
		return 1;
	}

	if (SCDynamicStoreCopyKeyList(store, CFSTR("(")) != NULL) {
		fprintf(stderr, "expected NULL for an invalid pattern\n");
		return 1;
	}

	printf("OK %ld\n", (long) CFArrayGetCount(keys));
	CFRelease(none);
	CFRelease(keys);
	CFRelease(store);
	return 0;
}
