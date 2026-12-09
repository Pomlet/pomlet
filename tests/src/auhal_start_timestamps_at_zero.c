// kAudioOutputUnitProperty_StartTimestampsAtZero on the HAL output units (HALOutput, DefaultOutput,
// SystemOutput): a readable and writable global UInt32, 1 by default, as AudioUnitProperties.h documents.
// No audio is started.
#include <AudioToolbox/AudioComponent.h>
#include <AudioUnit/AudioUnit.h>
#include <signal.h>
#include <stdio.h>
#include <unistd.h>

static int g_failures = 0;

#define CHECK(cond) do { if (!(cond)) { printf("FAIL %d: %s\n", __LINE__, #cond); g_failures++; } } while (0)

static void on_alarm(int sig)
{
	(void) sig;
	printf("FAIL: timed out\n");
	fflush(stdout);
	_exit(2);
}

static UInt32 get_value(AudioUnit unit, OSStatus* status)
{
	UInt32 value = 0xdeadbeef, size = sizeof(value);

	*status = AudioUnitGetProperty(unit, kAudioOutputUnitProperty_StartTimestampsAtZero, kAudioUnitScope_Global, 0,
		&value, &size);
	return value;
}

static OSStatus set_value(AudioUnit unit, UInt32 value)
{
	return AudioUnitSetProperty(unit, kAudioOutputUnitProperty_StartTimestampsAtZero, kAudioUnitScope_Global, 0,
		&value, sizeof(value));
}

static void check_unit(const char* name, OSType subtype)
{
	AudioComponentDescription desc = { kAudioUnitType_Output, subtype, kAudioUnitManufacturer_Apple, 0, 0 };
	AudioComponent component = AudioComponentFindNext(NULL, &desc);
	AudioUnit unit = NULL;
	OSStatus status;
	UInt32 size = 0, value;
	Boolean writable = false;

	printf("-- %s\n", name);
	if (component == NULL || AudioComponentInstanceNew(component, &unit) != noErr)
	{
		printf("FAIL: cannot instantiate %s\n", name);
		g_failures++;
		return;
	}

	status = AudioUnitGetPropertyInfo(unit, kAudioOutputUnitProperty_StartTimestampsAtZero, kAudioUnitScope_Global, 0,
		&size, &writable);
	CHECK(status == noErr && size == sizeof(UInt32) && writable);

	value = get_value(unit, &status);
	CHECK(status == noErr && value == 1);

	CHECK(set_value(unit, 0) == noErr);
	value = get_value(unit, &status);
	CHECK(status == noErr && value == 0);

	CHECK(set_value(unit, 1) == noErr);
	value = get_value(unit, &status);
	CHECK(status == noErr && value == 1);

	// Setting stays possible on an initialized unit, before it starts.
	CHECK(AudioUnitInitialize(unit) == noErr);
	CHECK(set_value(unit, 0) == noErr);
	value = get_value(unit, &status);
	CHECK(status == noErr && value == 0);
	AudioUnitUninitialize(unit);

	AudioComponentInstanceDispose(unit);
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	signal(SIGALRM, on_alarm);
	alarm(30);

	check_unit("HALOutput", kAudioUnitSubType_HALOutput);
	check_unit("DefaultOutput", kAudioUnitSubType_DefaultOutput);
	check_unit("SystemOutput", kAudioUnitSubType_SystemOutput);

	if (g_failures)
	{
		printf("FAILED %d\n", g_failures);
		return 1;
	}
	printf("ALL PASSED\n");
	return 0;
}
