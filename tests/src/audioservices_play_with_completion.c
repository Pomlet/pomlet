// AudioServicesPlay{System,Alert}SoundWithCompletion run their completion block
// once, asynchronously, and accept a NULL block.
#include <AudioToolbox/AudioServices.h>
#include <dispatch/dispatch.h>
#include <stdio.h>

int main(void)
{
	__block int calls = 0;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);

	AudioServicesPlaySystemSoundWithCompletion(1000, ^{ calls++; dispatch_semaphore_signal(done); });
	AudioServicesPlayAlertSoundWithCompletion(1000, ^{ calls++; dispatch_semaphore_signal(done); });
	AudioServicesPlayAlertSoundWithCompletion(1000, NULL);

	for (int i = 0; i < 2; i++) {
		if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0) {
			fprintf(stderr, "completion %d never ran\n", i);
			return 1;
		}
	}

	if (calls != 2) {
		fprintf(stderr, "expected 2 completions, got %d\n", calls);
		return 1;
	}

	printf("OK\n");
	return 0;
}
