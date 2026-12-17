#include <CarbonCore/OSUtils.h>
#include <limits.h>
#include <time.h>
#include <unistd.h>

// The computer name, as SCDynamicStoreCopyComputerName reports it
CFStringRef CSCopyMachineName(void)
{
	char name[_POSIX_HOST_NAME_MAX + 1];
	if (gethostname(name, sizeof(name)) != 0)
		return NULL;
	name[sizeof(name) - 1] = '\0';

	return CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
}

UInt32 TickCount(void)
{
	// Ticks are 1/60 s; the count wraps around like the 32-bit value it returns.
	uint64_t ns = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
	return (UInt32) ((ns / 1000) * 60 / 1000000);
}
