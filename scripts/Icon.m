// SPDX-License-Identifier: MIT
// Build the Finder icon from the panel's wood grain motif, without dependencies.
#import <AppKit/AppKit.h>
#include <math.h>

static NSColor *rgb(int c, CGFloat alpha) {
    return [NSColor colorWithSRGBRed:((c>>16)&255)/255. green:((c>>8)&255)/255.
                                 blue:(c&255)/255. alpha:alpha];
}

static void drawIcon(int pixels) {
    NSBezierPath *tile = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(95,95,834,834)
                                                        xRadius:185 yRadius:185];
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [NSShadow new];
    shadow.shadowOffset = NSMakeSize(0,-pixels*.018);
    shadow.shadowBlurRadius = pixels*.033;
    shadow.shadowColor = rgb(0x371706,.38);
    [shadow set];
    [rgb(0x873409,1) setFill]; [tile fill];
    [NSGraphicsContext restoreGraphicsState];
    NSGradient *amber = [[NSGradient alloc] initWithColors:@[rgb(0xffbf6c,1),rgb(0xe56c26,1),rgb(0x923512,1)]];
    [amber drawInBezierPath:tile angle:-72];
    [NSGraphicsContext saveGraphicsState]; [tile addClip];
    for (int i=0; i<10; i++) {
        NSBezierPath *ring = [NSBezierPath bezierPath];
        double radius = 85 + 64*i;
        for (int j=0; j<241; j++) {
            double a = 2*M_PI*j/240;
            double r = radius*(1+.049*sin(3*a+.26*i)+.028*sin(5*a+.8)+.012*cos(8*a));
            NSPoint p = NSMakePoint(401+1.02*r*cos(a),476+1.1*r*sin(a));
            if (!j) [ring moveToPoint:p]; else [ring lineToPoint:p];
        }
        [ring closePath]; ring.lineWidth = i%2 ? 10 : 6;
        [rgb(0x6a2a12,.20) setStroke]; [ring stroke];
    }
    [NSGraphicsContext restoreGraphicsState];
    [rgb(0xffe6be,.52) setStroke]; tile.lineWidth=7; [tile stroke];
    // Side profile of a hinge and the arc traced by its lid.
    NSBezierPath *arc=[NSBezierPath bezierPath];
    [arc appendBezierPathWithArcWithCenter:NSMakePoint(410,329) radius:232 startAngle:13 endAngle:96];
    arc.lineWidth=35; arc.lineCapStyle=NSLineCapStyleRound;
    [rgb(0xffebc6,.88) setStroke]; [arc stroke];
    NSBezierPath *lid=[NSBezierPath bezierPath];
    [lid moveToPoint:NSMakePoint(270,723)];
    [lid lineToPoint:NSMakePoint(410,329)];
    [lid lineToPoint:NSMakePoint(769,329)];
    lid.lineJoinStyle=NSLineJoinStyleRound; lid.lineCapStyle=NSLineCapStyleRound;
    lid.lineWidth=72; [rgb(0x82310f,.42) setStroke]; [lid stroke];
    lid.lineWidth=62; [rgb(0xfff8ed,1) setStroke]; [lid stroke];
    [rgb(0xfff8ed,1) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(344,263,132,132)] fill];
    [rgb(0x993c15,1) setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(383,302,54,54)] fill];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc!=2) return 2;
        for (int base=16; base<=512; base*=2) {
            if (base==64) continue;
            for (int scale=1; scale<=2; scale++) {
                int n=base*scale;
                NSBitmapImageRep *image = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                    pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                    isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
                if (!image) return 3;
                NSGraphicsContext *gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:image];
                [NSGraphicsContext saveGraphicsState]; NSGraphicsContext.currentContext=gc;
                CGContextScaleCTM(gc.CGContext,n/1024.,n/1024.);
                drawIcon(n);
                [NSGraphicsContext restoreGraphicsState];
                NSString *path=[NSString stringWithFormat:@"%s/icon_%dx%d%@.png",argv[1],base,base,scale==1?@"":@"@2x"];
                NSData *png=[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
                if (![png writeToFile:path atomically:YES]) return 4;
            }
        }
    }
    return 0;
}
