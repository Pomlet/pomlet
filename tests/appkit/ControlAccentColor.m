#import <AppKit/AppKit.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>
static void readRGB(NSColor *color,CGFloat *r,CGFloat *g,CGFloat *b,CGFloat *a) {
    NSColor *rgb=[color colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
    assert(rgb!=nil);
    [rgb getRed:r green:g blue:b alpha:a];
    assert(isfinite(*r)&&isfinite(*g)&&isfinite(*b)&&isfinite(*a));
    assert(*r>=0&&*r<=1&&*g>=0&&*g<=1&&*b>=0&&*b<=1&&*a>=0&&*a<=1);
}
int main(void) {
    NSAutoreleasePool *pool=[NSAutoreleasePool new];
    NSColor *accent=[[NSColor controlAccentColor] retain];
    assert(accent!=nil);
    NSString *catalog=[[accent catalogNameComponent] copy];
    NSString *name=[[accent colorNameComponent] copy];
    CGFloat r,g,b,a,baseR,baseG,baseB,baseAlpha;
    readRGB(accent,&baseR,&baseG,&baseB,&baseAlpha);
    assert(baseAlpha>0);
    for(unsigned repeat=0;repeat<5;repeat++) {
        NSAutoreleasePool *temporary=[NSAutoreleasePool new];
        for(unsigned i=0;i<3;i++) {
            CGFloat alpha=i*0.5;
            NSColor *translucent=[accent colorWithAlphaComponent:alpha];
            assert(translucent!=nil);
            readRGB(translucent,&r,&g,&b,&a);
            assert(fabs(a-alpha)<0.001);
            assert(fabs(r-baseR)<0.001&&fabs(g-baseG)<0.001&&fabs(b-baseB)<0.001);
        }
        NSColor *converted=[accent colorUsingColorSpaceName:NSDeviceRGBColorSpace];
        assert(converted!=nil);
        [temporary drain];
        readRGB(accent,&r,&g,&b,&a);
        assert(fabs(r-baseR)<0.001&&fabs(g-baseG)<0.001&&fabs(b-baseB)<0.001&&fabs(a-baseAlpha)<0.001);
        assert([[accent catalogNameComponent] isEqualToString:catalog]);
        assert([[accent colorNameComponent] isEqualToString:name]);
    }
    [catalog release]; [name release]; [accent release];
    puts("ControlAccentColor PASS");
    [pool drain]; return 0;
}
