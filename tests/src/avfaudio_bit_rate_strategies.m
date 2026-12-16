// Copyright (C) 2026 Lubos Dolezel
//
// The values of AVEncoderBitRateStrategyKey (AVAudioSettings.h) exist and are distinct strings.
//
// build: guest-cc.sh -o t avfaudio_bit_rate_strategies.m -framework Foundation -framework AVFAudio
// Prints PASS/FAIL lines; the exit status is the number of failures.

#import <Foundation/Foundation.h>
#import <AVFAudio/AVAudioSettings.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        NSArray *values = @[AVAudioBitRateStrategy_Constant, AVAudioBitRateStrategy_LongTermAverage,
                            AVAudioBitRateStrategy_VariableConstrained, AVAudioBitRateStrategy_Variable];
        int failures = 0;
        BOOL distinct = [[NSSet setWithArray: values] count] == [values count];
        printf("%s: four distinct strategies\n", distinct ? "PASS" : "FAIL");
        failures += !distinct;

        NSDictionary *settings = @{AVEncoderBitRateStrategyKey: AVAudioBitRateStrategy_Variable};
        BOOL found = [[settings objectForKey: AVEncoderBitRateStrategyKey] isEqual: AVAudioBitRateStrategy_Variable];
        printf("%s: usable as a settings value\n", found ? "PASS" : "FAIL");
        failures += !found;
        return failures;
    }
}
