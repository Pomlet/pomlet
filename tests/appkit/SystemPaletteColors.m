#import <AppKit/AppKit.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

// Native Mac samples in sRGB, Aqua followed by Dark Aqua.
static const struct {
    const char *selector;
    CGFloat components[2][4];
} samples[] = {
    {"systemRedColor", {{1, 0.219607843137, 0.235294117647, 1}, {1, 0.258823529412, 0.270588235294, 1}}},
    {"systemGreenColor", {{0.203921568627, 0.780392156863, 0.349019607843, 1}, {0.188235294118, 0.819607843137, 0.345098039216, 1}}},
    {"systemBlueColor", {{0, 0.533333333333, 1, 1}, {0, 0.56862745098, 1, 1}}},
    {"systemOrangeColor", {{1, 0.552941176471, 0.156862745098, 1}, {1, 0.572549019608, 0.188235294118, 1}}},
    {"systemYellowColor", {{1, 0.8, 0, 1}, {1, 0.839215686275, 0, 1}}},
    {"systemBrownColor", {{0.674509803922, 0.498039215686, 0.36862745098, 1}, {0.717647058824, 0.541176470588, 0.4, 1}}},
    {"systemPinkColor", {{1, 0.176470588235, 0.333333333333, 1}, {1, 0.21568627451, 0.372549019608, 1}}},
    {"systemPurpleColor", {{0.796078431373, 0.188235294118, 0.878431372549, 1}, {0.858823529412, 0.203921568627, 0.949019607843, 1}}},
    {"systemGrayColor", {{0.556862745098, 0.556862745098, 0.576470588235, 1}, {0.596078431373, 0.596078431373, 0.61568627451, 1}}},
    {"systemTealColor", {{0, 0.764705882353, 0.81568627451, 1}, {0, 0.823529411765, 0.878431372549, 1}}},
    {"systemIndigoColor", {{0.380392156863, 0.333333333333, 0.960784313725, 1}, {0.427450980392, 0.486274509804, 1, 1}}},
    {"systemMintColor", {{0, 0.78431372549, 0.701960784314, 1}, {0, 0.854901960784, 0.764705882353, 1}}},
    {"systemCyanColor", {{0, 0.752941176471, 0.909803921569, 1}, {0.235294117647, 0.827450980392, 0.996078431373, 1}}},
};

static void check(BOOL condition, const char *message) {
    if (!condition) {
        fprintf(stderr, "SYSTEM PALETTE FAIL %s\n", message);
        exit(26);
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (NSUInteger i = 0; i < sizeof(samples) / sizeof(samples[0]); i++) {
            SEL selector = NSSelectorFromString([NSString stringWithUTF8String:samples[i].selector]);
            check([NSColor respondsToSelector:selector], samples[i].selector);
            NSColor *color = [[NSColor performSelector:selector] retain];
            check(color != nil, "system color exists");
            // Aqua keeps the macOS 10.14 hues that upstream pins (appkit-system-catalog-colors.m); Dark Aqua is macOS 26.
            for (NSUInteger appearance = 1; appearance < 2; appearance++) {
                NSString *name = appearance ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua;
                [[NSAppearance appearanceNamed:name] performAsCurrentDrawingAppearance:^{
                    CGFloat actual[4];
                    [[color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]
                            getRed:&actual[0] green:&actual[1] blue:&actual[2] alpha:&actual[3]];
                    for (NSUInteger channel = 0; channel < 4; channel++)
                        check(fabs(actual[channel] - samples[i].components[appearance][channel]) < 2e-6,
                                samples[i].selector);
                }];
            }
            [color release];
        }
        puts("SYSTEM PALETTE PASS thirteen native hues across Aqua and Dark Aqua");
    }
    return 0;
}
