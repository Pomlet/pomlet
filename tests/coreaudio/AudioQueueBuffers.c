#include <AudioToolbox/AudioToolbox.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

// Allow this SDK fixture to exercise queue lifecycle before optional buffer exports land.
extern OSStatus AudioQueueAllocateBuffer(AudioQueueRef, UInt32, AudioQueueBufferRef *) __attribute__((weak_import));
extern OSStatus AudioQueueAllocateBufferWithPacketDescriptions(AudioQueueRef, UInt32, UInt32, AudioQueueBufferRef *) __attribute__((weak_import));
extern OSStatus AudioQueueFreeBuffer(AudioQueueRef, AudioQueueBufferRef) __attribute__((weak_import));
extern OSStatus AudioQueueEnqueueBuffer(AudioQueueRef, AudioQueueBufferRef, UInt32, const AudioStreamPacketDescription *) __attribute__((weak_import));
extern void AudioServicesPlayAlertSound(SystemSoundID) __attribute__((weak_import));

static void callback(void *data, AudioQueueRef queue, AudioQueueBufferRef buffer)
{ (void)data; (void)queue; (void)buffer; assert(!"unsupported queue must not invoke playback callback"); }
int main(int argc, char **argv)
{
    AudioStreamBasicDescription format = { .mSampleRate = 44100, .mFormatID = kAudioFormatLinearPCM, .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked, .mBytesPerPacket = 4, .mFramesPerPacket = 1, .mBytesPerFrame = 4, .mChannelsPerFrame = 2, .mBitsPerChannel = 16 };
    if (argc == 2 && strcmp(argv[1], "--alert-only") == 0) {
        assert(AudioServicesPlayAlertSound != NULL);
        AudioServicesPlayAlertSound(0);
        puts("PASS AudioServices alert symbol forwards to unsupported system sound stub");
        return 0;
    }

    AudioQueueRef queue = NULL;
    assert(AudioQueueNewOutput(NULL, callback, NULL, NULL, NULL, 0, &queue) == -50 && queue == NULL);
    assert(AudioQueueNewOutput(&format, NULL, NULL, NULL, NULL, 0, &queue) == -50 && queue == NULL);
    assert(AudioQueueNewOutput(&format, callback, NULL, NULL, NULL, 0, NULL) == -50);
    for (int run = 0; run < 2; ++run) {
        for (int mode = 0; mode < 2; ++mode) {
            assert(AudioQueueNewOutput(&format, callback, NULL,
                run ? CFRunLoopGetCurrent() : NULL,
                mode ? kCFRunLoopDefaultMode : NULL, 0, &queue) == 0);
            assert(AudioQueueDispose(queue, true) == 0);
        }
    }
    if (argc == 2 && strcmp(argv[1], "--lifecycle-only") == 0) {
        puts("PASS AudioQueue required parameters and all optional runloop/mode lifecycle combinations; scheduling unsupported");
        return 0;
    }

    assert(AudioQueueAllocateBuffer && AudioQueueAllocateBufferWithPacketDescriptions && AudioQueueFreeBuffer && AudioQueueEnqueueBuffer);
    assert(AudioQueueNewOutput(&format, callback, NULL, NULL, NULL, 0, &queue) == 0 && queue);
    AudioQueueBufferRef buffer = NULL;
    assert(AudioQueueAllocateBuffer(queue, 32, NULL) == -50);
    assert(AudioQueueAllocateBuffer(NULL, 32, &buffer) == -50);
    assert(AudioQueueAllocateBufferWithPacketDescriptions(queue, 32, 3, &buffer) == 0);
    assert(buffer && buffer->mAudioData && buffer->mAudioDataBytesCapacity == 32);
    assert(buffer->mAudioDataByteSize == 0 && buffer->mUserData == NULL);
    assert(buffer->mPacketDescriptions && buffer->mPacketDescriptionCapacity == 3 && buffer->mPacketDescriptionCount == 0);
    for (int i = 0; i < 3; ++i) {
        assert(buffer->mPacketDescriptions[i].mStartOffset == 0);
        assert(buffer->mPacketDescriptions[i].mVariableFramesInPacket == 0);
        assert(buffer->mPacketDescriptions[i].mDataByteSize == 0);
    }
    memset(buffer->mAudioData, 0x55, 32);
    buffer->mAudioDataByteSize = 32;
    assert(AudioQueueEnqueueBuffer(queue, NULL, 0, NULL) == -50);
    assert(AudioQueueEnqueueBuffer(NULL, buffer, 0, NULL) == -50);
    assert(AudioQueueFreeBuffer(NULL, buffer) == -50);
    assert(AudioQueueEnqueueBuffer(queue, buffer, 0, NULL) == -4);
    assert(AudioQueueFreeBuffer(queue, buffer) == 0);
    assert(AudioQueueFreeBuffer(queue, NULL) == -50);
    assert(AudioQueueAllocateBuffer(queue, 0, &buffer) == 0 && buffer);
    assert(buffer->mAudioDataBytesCapacity == 0 && buffer->mPacketDescriptions == NULL);
    assert(AudioQueueFreeBuffer(queue, buffer) == 0);
    assert(AudioQueueDispose(queue, true) == 0);
    puts("PASS AudioQueue buffer capacity, zero initialization, allocation/free and truthful unsupported enqueue; playback unsupported");
    return 0;
}
