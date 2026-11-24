#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

static void check(NSColor *base, NSColor *disabled, CGFloat factor) {
    CGFloat r,g,b,a,dr,dg,db,da;
    [[base colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]
        getRed:&r green:&g blue:&b alpha:&a];
    [[disabled colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]
        getRed:&dr green:&dg blue:&db alpha:&da];
    // Native effect colors may quantize components during color-space conversion.
    assert(fabs(r-dr)<1.0/255 && fabs(g-dg)<1.0/255 && fabs(b-db)<1.0/255);
    assert(fabs(da-a*factor)<1e-5);
}

static void checkPressedEffects(void) {
    // Recorded from macOS x86_64 in sRGB: appearance, source, effect, RGBA bytes.
    static const unsigned char expected[2][3][3][4] = {
    {
        {{27,74,121,255}, {8,52,95,255}, {8,52,95,255}},
        {{24,47,71,158}, {22,44,66,182}, {22,44,66,182}},
        {{98,98,98,255}, {74,74,74,255}, {74,74,74,255}}
    },
    {
        {{97,148,199,255}, {133,184,235,255}, {112,163,214,255}},
        {{72,97,123,174}, {108,133,159,210}, {87,112,138,189}},
        {{174,174,174,255}, {210,210,210,255}, {189,189,189,255}}
    }
    };
    NSArray *colors = @[[NSColor colorWithSRGBRed:.2 green:.4 blue:.6 alpha:1],
                        [NSColor colorWithSRGBRed:.2 green:.4 blue:.6 alpha:.5],
                        [NSColor colorWithSRGBRed:.5 green:.5 blue:.5 alpha:1]];
    NSColorSystemEffect effects[] = {NSColorSystemEffectPressed,
        NSColorSystemEffectDeepPressed, NSColorSystemEffectRollover};
    for (unsigned source = 0; source < 3; ++source) {
        for (unsigned effect = 0; effect < 3; ++effect) {
            NSColor *color = [colors[source] colorWithSystemEffect:effects[effect]];
            for (unsigned dark = 0; dark < 2; ++dark) {
                NSAppearance *appearance = [NSAppearance appearanceNamed:dark
                    ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
                [appearance performAsCurrentDrawingAppearance:^{
                    CGFloat rgba[4];
                    [[color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]]
                        getRed:&rgba[0] green:&rgba[1] blue:&rgba[2] alpha:&rgba[3]];
                    for (unsigned component = 0; component < 4; ++component)
                        assert(fabs(rgba[component] - expected[dark][source][effect][component]/255.0) < 1.01/255);
                }];
            }
        }
    }
}

int main(void) { @autoreleasepool {
    [NSApplication sharedApplication];
    for (NSColor *base in @[[NSColor colorWithSRGBRed:.2 green:.4 blue:.6 alpha:.8],
                            [NSColor labelColor]]) {
        NSColor *none = [base colorWithSystemEffect:NSColorSystemEffectNone];
        NSColor *disabled = [base colorWithSystemEffect:NSColorSystemEffectDisabled];
        [[NSAppearance appearanceNamed:NSAppearanceNameAqua] performAsCurrentDrawingAppearance:^{
            check(base, none, 1);
            check(base, disabled, .35);
        }];
        [[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua] performAsCurrentDrawingAppearance:^{
            check(base, none, 1);
            check(base, disabled, .5);
        }];
    }
    checkPressedEffects();
    puts("PASS appearance-dependent color effects and native pressed/hover RGBA samples");
} }
