// SPDX-License-Identifier: MIT
// LidChest · macOS 26+ · Apple silicon
#import <Cocoa/Cocoa.h>
#import <IOKit/hid/IOHIDLib.h>
#import <IOKit/IOKitLib.h>
#include <math.h>
#include <assert.h>

#import <ApplicationServices/ApplicationServices.h>
#include <unistd.h>
typedef struct {
 int buf[3],count,prev,dir,origin,changes;
 double changed,lastSound,lastTick;
 BOOL active,armed,latched;
} Motion;
typedef struct { int dir; double speed; BOOL crack; } Event;
static Event update(Motion *m,int x,double now){
 Event e={0,0};
 if(m->count && now-m->lastTick>.4)*m=(Motion){.latched=m->latched};
 m->lastTick=now;
 m->buf[m->count++%3]=x;
 if(m->count<3)return e;
 int a=m->buf[0],b=m->buf[1],c=m->buf[2];
 int v=MAX(MIN(a,b),MIN(MAX(a,b),c));
 if(m->count==3){m->prev=v;if(v<=105)m->latched=NO;m->armed=!m->latched&&v<=127;return e;}
 double dt=now-m->changed;
 if(dt>.38){m->changes=0;m->active=NO;}
 int d=v-m->prev;
 if(!d)return e;
 if(abs(d)>22){*m=(Motion){.buf={v,v,v},.count=3,.prev=v,.lastTick=now,.armed=v<=105,.latched=m->latched&&v>105};return e;}
 int dir=d>0?1:-1;
 if(!m->changes||m->dir!=dir){
  m->origin=m->prev;m->dir=dir;m->changes=0;m->active=NO;
 }
 m->prev=v;m->changed=now;
 if(++m->changes>=2 && abs(v-m->origin)>=3)m->active=YES;
 if(!m->active)return e;

 if(v<=105){m->armed=YES;m->latched=NO;}
 if(dir>0&&m->armed&&v>=131&&m->origin<131){
  m->armed=NO;m->latched=YES;e.crack=YES;return e;
 }
 if(now-m->lastSound>=.069){
  m->lastSound=now;e.dir=dir;
  e.speed=MIN(1.,abs(d)/MAX(.035,dt)/160.);
 }
 return e;
}
// Short overlapping segments of the same take form a continuous gesture.
// Every sixth segment moves to a different recording. Separate closing takes
// retain the decay of each physical release rather than playing in reverse.
enum {rate=24000, frames=2880, stride=1920, clip=12480, takes=16};
static NSData *bank;
static int woodPeak;
typedef struct { int prev[3],direction,index; double time,gain; } Gesture;
static Gesture motionAudio={.prev={-1,-1,-1}};
static int choose(int lo,int count,int prev){
 if(prev<lo||prev>=lo+count)return lo+arc4random_uniform(count);
 int j=lo+arc4random_uniform(count-1);
 return j>=prev?j+1:j;
}
static NSData *segment(Gesture *g,int dir,double speed,double now){
 if(bank.length!=takes*clip*sizeof(int16_t))return nil;
 int kind=dir>0?0:dir<0?1:2;
 BOOL fresh=dir==0||dir!=g->direction||now-g->time>.135;
 BOOL start=fresh||g->index>=6;
 if(start){
  g->prev[kind]=choose(kind*6,kind==2?4:6,g->prev[kind]);
  g->index=0;
  g->gain=.88+.12*arc4random_uniform(1000)/999.;
 }
 int offset=dir==0?arc4random_uniform(clip-frames):stride*g->index++;
 g->time=now;g->direction=dir;
 const int16_t *src=(const int16_t *)bank.bytes+clip*g->prev[kind]+offset;
 double level=g->gain*(dir==0?.8:.54+.44*sqrt(MAX(0.,MIN(speed,1.))));
 NSMutableData *wav=[NSMutableData dataWithLength:44+frames*2];
 unsigned char *b=wav.mutableBytes;
 memcpy(b,"RIFF\0\0\0\0WAVEfmt ",16);
 uint32_t header[]={frames*2+36,16,rate,rate*2,frames*2};
 memcpy(b+4,header,4);memcpy(b+16,header+1,4);
 b[20]=1;b[22]=1;memcpy(b+24,header+2,8);b[32]=2;b[34]=16;
 memcpy(b+36,"data",4);memcpy(b+40,header+4,4);
 int16_t *pcm=(int16_t *)(b+44);
 for(int i=0;i<frames;i++){
  double u=MIN(1.,MIN(i/(fresh?336.:960.),(frames-1-i)/960.));
  double gain=.5-.5*cos(M_PI*u);
  if(dir && g->index==6 && i>stride)gain=sin(u*M_PI_2);
  if(!fresh && start && i<960)gain=sin(u*M_PI_2);
  pcm[i]=lrint(src[i]*gain*level);
  woodPeak=MAX(woodPeak,abs(pcm[i]));
 }
 assert(!pcm[0]&&!pcm[frames-1]);
 return wav;
}
static NSSound *wood(int dir,double speed){
 NSData *bytes=segment(&motionAudio,dir,speed,NSProcessInfo.processInfo.systemUptime);
 return bytes?[[NSSound alloc] initWithData:bytes]:nil;
}
#import <AVFoundation/AVFoundation.h>
static BOOL guitar;
static NSSound *chord;
static NSData *strings;
static AVAudioPlayer *slide;
static int recent[4]={-1,-1,-1,-1};
typedef struct {int direction; BOOL fast; double last;} Stroke;
static Stroke stroke;
static int selectTake(Stroke *g,int dir,double speed,double now){
 if(dir==0)return -1;
 BOOL fast=speed>=.27;
 BOOL fresh=g->direction!=dir||now-g->last>.36;
 BOOL rise=!fresh&&!g->fast&&speed>.46;
 g->last=now;
 if(!fresh&&!rise)return -1;
 g->direction=dir;g->fast=fast;
 int group=(fast?2:0)+(dir<0);
 return recent[group]=choose(group*2,2,recent[group]);
}
static void stopSlide(void){
 [slide stop];slide=nil;stroke=(Stroke){0};
}
static NSData *takeWav(int n){
 if(n<0||n>=8||strings.length!=8*8640*2)return nil;
 int count=n<4?2880:8640;
 NSMutableData *wav=[NSMutableData dataWithLength:44+count*2];
 unsigned char *b=wav.mutableBytes;
 memcpy(b,"RIFF\0\0\0\0WAVEfmt ",16);
 uint32_t header[]={count*2+36,16,rate,rate*2,count*2};
 memcpy(b+4,header,4);memcpy(b+16,header+1,4);
 b[20]=1;b[22]=1;memcpy(b+24,header+2,8);b[32]=2;b[34]=16;
 memcpy(b+36,"data",4);memcpy(b+40,header+4,4);
 memcpy(b+44,(const char *)strings.bytes+n*8640*2,count*2);
 return wav;
}
static void decaySlide(double now){
 if(slide && now-stroke.last>.102){
  AVAudioPlayer *tail=slide;slide=nil;
  [tail setVolume:0 fadeDuration:.028];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,35*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[tail stop];});
 }
}
static BOOL glide(Event e){
 double now=NSProcessInfo.processInfo.systemUptime;
 int n=selectTake(&stroke,e.dir,e.speed,now);
 if(n<0)return YES; // Already in this stroke. Never retrigger a sustained motion.
 [slide stop];
 slide=[[AVAudioPlayer alloc] initWithData:takeWav(n) error:nil];
 slide.volume=n<4?.36+.36*e.speed:.48+.36*e.speed;
 slide.numberOfLoops=0;
 return [slide play];
}

enum Effect { All, Creak, Snap, Angle, Resize, Fold, Total };
static BOOL choices[Total]={YES,YES,YES,YES,YES,YES};
static BOOL enabled(enum Effect effect){return choices[All]&&choices[effect];}
static NSString *keys[Total]={@"Master",@"Creak",@"Snap",@"Angle",@"Resize",@"Fold"};
static NSURL *settings;
static NSDictionary *saved;
static BOOL testing, trustedNow;
static BOOL askForWindowSounds(const char *,Boolean (*)(CFDictionaryRef));
static BOOL wantsPerspective,accessOK,streamIssue;
static void refreshControls(void);
static int startupFailure(int code,NSString *message);
static void loadPreferences(void){
 saved=[NSDictionary dictionaryWithContentsOfURL:settings];
 wantsPerspective=[saved[@"LivePerspective"] isEqual:@YES];
 guitar=![saved[@"Preset"] isEqual:@"Wood"];
 for(int i=0;i<Total;i++){
  id value=saved[keys[i]];
  choices[i]=[value isKindOfClass:NSNumber.class]?[value boolValue]:YES;
 }
}
static BOOL savePreferences(NSString *position){
 NSMutableDictionary *values=[saved mutableCopy]?:[NSMutableDictionary dictionary];
 values[@"LivePerspective"]=@(wantsPerspective);
 values[@"Preset"]=guitar?@"Fret Slide":@"Wood";
 for(int i=0;i<Total;i++)values[keys[i]]=@(choices[i]);
 if(position)values[@"Corner"]=position;
 else if(saved[@"Corner"])values[@"Corner"]=saved[@"Corner"];
 NSError *error=nil;
 if(![NSFileManager.defaultManager createDirectoryAtURL:settings.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error] ||
    ![values writeToURL:settings error:&error]){
  NSLog(@"LidChest could not save controls: %@",error);return NO;
 }
 saved=values;return YES;
}
static enum Effect layerKind[3];

static NSSound *layers[3];
static NSSound *snap;
static BOOL playSnap(void){
 if(!enabled(Snap))return NO;
 for(int i=0;i<3;i++)if(!guitar||layerKind[i]!=Resize)[layers[i] stop];
 stopSlide();
 return guitar?[chord play]:[snap play];
}
static BOOL creak(Event e){
 enum Effect kind=e.dir?Creak:Resize;
 if(!enabled(kind)||snap.playing||(chord.playing&&e.dir))return NO;
 if(guitar&&e.dir)return glide(e);
 static int index;
 int i=index++%3;
 [layers[i] stop];layerKind[i]=kind;layers[i]=wood(e.dir,e.speed);
 return [layers[i] play];
}
static IOHIDDeviceRef lid;
static Motion state;
static BOOL logged;
static BOOL suspended;
static int errors;

static AXObserverRef observer;
static pid_t target;
static double after;
static BOOL acceptResize(double now){
 if(suspended || now<after)return NO;
 after=now+.20;
 return YES;
}
static void resized(AXObserverRef o,AXUIElementRef unused,CFStringRef name,void *ctx){
 if(o==observer && CFEqual(name,kAXWindowResizedNotification) && acceptResize(NSProcessInfo.processInfo.systemUptime))
  creak((Event){0,0});
}
static BOOL canWatch(BOOL trusted){return trusted&&!suspended&&enabled(Resize);}
static void watch(void){
 BOOL trusted=AXIsProcessTrusted();
 if(trusted!=trustedNow){trustedNow=trusted;refreshControls();}
 pid_t pid=canWatch(trusted)?NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier:0;
 if(pid==target)return;
 if(observer){
  CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),kCFRunLoopCommonModes);
  CFRelease(observer);observer=NULL;
 }
 target=pid;
 if(pid<=0 || pid==getpid())return;
 after=NSProcessInfo.processInfo.systemUptime+.35;
 AXUIElementRef app=AXUIElementCreateApplication(pid);
 if(app && AXObserverCreate(pid,resized,&observer)==kAXErrorSuccess){
  AXUIElementSetMessagingTimeout(app,.12);
  AXError err=AXObserverAddNotification(observer,app,kAXWindowResizedNotification,NULL);
  if(!err)CFRunLoopAddSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),kCFRunLoopCommonModes);
  else {CFRelease(observer);observer=NULL;if(err==kAXErrorCannotComplete)target=0;}
 }
 if(app)CFRelease(app);
}
#import <AppKit/NSGlassEffectView.h>
#import <CoreGraphics/CoreGraphics.h>
@interface AnglePanel : NSPanel
@end
@implementation AnglePanel
-(BOOL)canBecomeKeyWindow{return NO;}
-(BOOL)canBecomeMainWindow{return NO;}
@end

@interface HingeGlyph : NSView
@property(nonatomic) double degrees;
@end
@implementation HingeGlyph
-(void)drawRect:(NSRect)dirty{
 double a=self.degrees*M_PI/180.;
 NSPoint p=NSMakePoint(13,9);
 NSBezierPath *arc=[NSBezierPath bezierPath];
 [arc appendBezierPathWithArcWithCenter:p radius:10 startAngle:0 endAngle:self.degrees];
 arc.lineWidth=1.4;arc.lineCapStyle=NSLineCapStyleRound;
 [NSColor.secondaryLabelColor setStroke];[arc stroke];
 NSBezierPath *b=[NSBezierPath bezierPath];
 b.lineWidth=2.15;b.lineCapStyle=NSLineCapStyleRound;
 [b moveToPoint:NSMakePoint(31,9)];[b lineToPoint:p];
 [b lineToPoint:NSMakePoint(MAX(1.5,p.x+18*cos(a)),p.y+18*sin(a))];
 [NSColor.labelColor setStroke];[b stroke];
 [NSColor.labelColor setFill];
 [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(10.8,6.8,4.4,4.4)] fill];
}
@end

static AnglePanel *hud;
static NSTextField *number;
static HingeGlyph *glyph;
static NSTimer *hold,*fade;
static double stamp(void){return NSProcessInfo.processInfo.systemUptime;}
static const double stay=.52,disappear=.16;
static NSScreen *builtIn(void){
 for(NSScreen *s in NSScreen.screens){
  NSNumber *key=s.deviceDescription[@"NSScreenNumber"];
  if(key && CGDisplayIsBuiltin(key.unsignedIntValue))return s;
 }
 return nil;
}
#import <QuartzCore/QuartzCore.h>
static NSGlassEffectView *plate;
static NSView *carrier;
static double hudHeight,hudCenter,hudTilt=100;
static BOOL hudProjected;
static const double eyeDistance=2.5;
// Invert the desktop shader's ray mapping in local AppKit coordinates.
// Keep the correction near the hinge and smoothly limit it at shallow
// openings. The exact inverse becomes singular as the lid closes.
static CATransform3D badgeMap(double angle,double height,double y){
 double pitch=fmax(0,100-angle);
 if(pitch>36)pitch=36+9*tanh((pitch-36)/9);
 double radians=pitch*M_PI/180.,s=sin(radians),D=eyeDistance;
 double K=D*cos(radians)-.5*s,b=s/fmax(1,height),B=K+b*y;
 CATransform3D m=CATransform3DIdentity;
 m.m11=K/B;m.m22=(D-y*b)/B;m.m24=b/B;m.m42=y*(D/B-1);
 return m;
}
static void positionBadge(double angle){
 hudTilt=angle;
 if(!carrier||!hudHeight)return;
 CALayer *layer=carrier.layer;
 CGPoint pivot=CGPointMake(CGRectGetWidth(layer.bounds)*layer.anchorPoint.x,
                            CGRectGetHeight(layer.bounds)*layer.anchorPoint.y);
 CGPoint center=CGPointMake(NSMidX(plate.frame),NSMidY(plate.frame));
 CGFloat x=center.x-pivot.x,y=center.y-pivot.y;
 CATransform3D t=CATransform3DIdentity;
 if(angle<100){
  t=badgeMap(angle,hudHeight,hudCenter);
  // NSView supplies a bottom-up local coordinate system here. Transform
  // its sublayers around the badge center, independent of layer anchors.
  t=CATransform3DConcat(CATransform3DMakeTranslation(-x,-y,0),t);
  t=CATransform3DConcat(t,CATransform3DMakeTranslation(x,y,0));
 }
 [CATransaction begin];[CATransaction setDisableActions:YES];
 layer.sublayerTransform=t;
 [CATransaction commit];
}
static void tiltBadge(double angle,BOOL projected){
 hudProjected=projected;
 hudTilt=projected?angle:100;
 if(hud.visible)positionBadge(hudTilt);
}

static void buildPanel(void){
 NSRect frame=NSMakeRect(0,0,184,ceil(builtIn().frame.size.height*.22)+104);
 hud=[[AnglePanel alloc] initWithContentRect:frame
  styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
  backing:NSBackingStoreBuffered defer:NO];
 hud.opaque=NO;hud.backgroundColor=NSColor.clearColor;hud.hasShadow=NO;
 hud.ignoresMouseEvents=YES;hud.hidesOnDeactivate=NO;hud.releasedWhenClosed=NO;
 hud.excludedFromWindowsMenu=YES;hud.restorable=NO;hud.animationBehavior=NSWindowAnimationBehaviorNone;
 hud.level=NSStatusWindowLevel;
 hud.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|
  NSWindowCollectionBehaviorTransient|NSWindowCollectionBehaviorIgnoresCycle|
  NSWindowCollectionBehaviorCanJoinAllApplications|NSWindowCollectionBehaviorFullScreenAuxiliary;
 carrier=[[NSView alloc] initWithFrame:frame];carrier.wantsLayer=YES;
 NSGlassEffectView *glass=[[NSGlassEffectView alloc] initWithFrame:NSMakeRect(14,25,156,54)];
 plate=glass;plate.wantsLayer=YES;
 glass.style=NSGlassEffectViewStyleRegular;glass.cornerRadius=27;
 NSView *face=[[NSView alloc] initWithFrame:glass.bounds];
 glyph=[[HingeGlyph alloc] initWithFrame:NSMakeRect(16,10,34,34)];
 number=[NSTextField labelWithString:@"100°"];
 number.font=[NSFont monospacedDigitSystemFontOfSize:25 weight:NSFontWeightSemibold];
 number.textColor=NSColor.labelColor;number.alignment=NSTextAlignmentCenter;
 number.drawsBackground=NO;number.selectable=NO;number.editable=NO;
 [face addSubview:glyph];[face addSubview:number];
 glass.contentView=face;[carrier addSubview:plate];hud.contentView=carrier;
 plate.layer.shadowOpacity=.16;plate.layer.shadowRadius=5;plate.layer.shadowOffset=CGSizeMake(0,-2);
 plate.layer.shadowPath=[NSBezierPath bezierPathWithRoundedRect:plate.bounds xRadius:27 yRadius:27].CGPath;
}
static void dismissAngle(void){
 [hold invalidate];hold=nil;[fade invalidate];fade=nil;
 if(hud){hud.alphaValue=0;[hud orderOut:nil];}
}
static void easeTo(double goal,double duration){
 [fade invalidate];fade=nil;
 double initial=hud.alphaValue,t0=stamp();
 if(duration<=0 || fabs(goal-initial)<.001){
  hud.alphaValue=goal;
  if(!goal)dismissAngle();
  return;
 }
 fade=[NSTimer scheduledTimerWithTimeInterval:1./60 repeats:YES block:^(NSTimer *t){
  double p=MIN(1.,(stamp()-t0)/duration);
  hud.alphaValue=initial+(goal-initial)*p*p*(3-2*p);
  if(p>=1){[t invalidate];fade=nil;if(!goal)dismissAngle();}
 }];
}
static void showValue(double value,BOOL decimal){
 if(!hud.visible){
  NSScreen *s=builtIn();if(!s)return;
  if(!hud)buildPanel();
  NSRect f=s.visibleFrame;
  NSPoint p=NSMakePoint(round(NSMidX(f)-92),round(NSMinY(f)+f.size.height*.11-25));
  hudHeight=s.frame.size.height;hudCenter=p.y+52-NSMinY(s.frame);
  [hud setFrameOrigin:p];positionBadge(hudProjected?hudTilt:100);
  hud.alphaValue=0;
 }
 number.stringValue=decimal?[NSString stringWithFormat:@"%.1f°",value]:[NSString stringWithFormat:@"%d°",(int)value];
 CGFloat w=ceil(number.intrinsicContentSize.width)+4,h=ceil(number.intrinsicContentSize.height);
 CGFloat x=round((156-(32+8+w))*.5);
 number.frame=NSMakeRect(x+40,round((54-h)/2),w,h);
 [glyph setFrameOrigin:NSMakePoint(x,10)];
 glyph.degrees=value;glyph.needsDisplay=YES;
 if(!hud.visible)[hud orderFrontRegardless];
 BOOL reduce=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
 if(!hold)easeTo(1,reduce?0:.08);
 [hold invalidate];
 hold=[NSTimer scheduledTimerWithTimeInterval:stay repeats:NO block:^(NSTimer *t){
  hold=nil;easeTo(0,reduce?0:disappear);
 }];
}
static void showFine(int tenths){showValue(tenths*.1,YES);}
static void showAngle(int value){showValue(value,NO);}
typedef struct {
 int last,start,sign,steps,shown,trend;
 double moved;
 BOOL seeded,pending;
} Gauge;
static Gauge gauge;
static void resetHUD(void){gauge=(Gauge){0};dismissAngle();}
static void trackAngle(Motion *m,double now){
 // Audio already filtered isolated spikes and discontinuities.
 if(m->count<=3||!gauge.seeded){
  if(gauge.seeded)resetHUD();
  if(m->count>=3)gauge=(Gauge){.seeded=YES,.last=m->prev,.shown=m->prev};
  return;
 }
 int v=m->prev,d=v-gauge.last;
 if(!d){
  // A small, fast adjustment can land on a single new integer.
  // Wait for that reading to persist before accepting it.
  if(gauge.pending&&now-gauge.moved>=.12){
   gauge.pending=NO;
   gauge.trend=gauge.sign;gauge.shown=v;
   showAngle(v);
  }
  return;
 }
 int sign=d>0?1:-1;
 if(sign!=gauge.sign || now-gauge.moved>.75){
  gauge.steps=0;gauge.start=gauge.last;gauge.sign=sign;
 }
 gauge.last=v;gauge.moved=now;gauge.steps++;
 gauge.pending=NO;
 int travel=abs(v-gauge.start);
 BOOL confirmed=gauge.steps>=2 && travel>=3;
 BOOL following=hud.visible && sign==gauge.trend && (v-gauge.shown)*sign>0;
 if((confirmed||following)&&gauge.shown!=v){
  gauge.trend=sign;
  gauge.shown=v;
  showAngle(v);
 }else if(travel>=3 && abs(v-gauge.shown)>=3)gauge.pending=YES;
}

// Standard mode uses only a macOS material. The optional in-memory renderer
// also requires the switch and a successful system access preflight.
// Reference studies: empirical.health/blog/iphone-duo-comparison/technical-notes.html
// and armandsumo.com/posts/iphone-duo-transition/ . No media assets embedded.
#import <QuartzCore/QuartzCore.h>
#import <IOKit/IOMessage.h>
#import <IOKit/pwr_mgt/IOPM.h>
static const double clearAt=100.0;
static double unit(double x){return fmin(1.,fmax(0.,x));}
static double smooth(double x){x=unit(x);return x*x*(3-2*x);}
typedef struct {double fog,shade,glint;} Optics;
static Optics optics(double angle,double d){
 double p=unit(angle/clearAt),z=1-p;
 double s=sin(z*M_PI_2),gap=s*d*d*d;
 double fog=.99*(1-exp(-8*gap))*smooth(s/.33);
 double upper=.997*(1-pow(p,2.95)),lower=.19*z*z;
 double shade=lower+(upper-lower)*smooth((d-.02)/(.73+.19*p));
 double fade=smooth((angle-21.5)/13.5);
 shade=1-(1-shade)*(1-.965*(1-fade)*smooth(d/.42));
 double glint=.017*sin(z*M_PI)*pow(unit(1-fabs(d-.26-.6*s)*4),2)*(1-shade);
 return (Optics){fog,shade,glint};
}
static NSImage *focusMask(double angle){
 // One-dimensional field, expanded by AppKit across the full width.
 return [NSImage imageWithSize:NSMakeSize(8,512) flipped:NO drawingHandler:^BOOL(NSRect b){
  CGFloat stops[33];NSMutableArray *colors=[NSMutableArray arrayWithCapacity:33];
  for(int i=0;i<=32;i++){
   stops[i]=i/32.;
   [colors addObject:[NSColor colorWithWhite:1 alpha:optics(angle,stops[i]).fog]];
  }
  NSGradient *g=[[NSGradient alloc] initWithColors:colors atLocations:stops colorSpace:NSColorSpace.genericRGBColorSpace];
  [g drawFromPoint:NSZeroPoint toPoint:NSMakePoint(0,b.size.height) options:0];
  return YES;
 }];
}

#import <Metal/Metal.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <simd/simd.h>


static AnglePanel *desk;
static BOOL readyToReveal(void);
static BOOL glassAllowed(void);
static BOOL mayRead(void){
 return !testing&&wantsPerspective&&accessOK&&enabled(Fold)&&glassAllowed()&&readyToReveal();
}

// The shader runs entirely locally. Textures are transient, never serialized.

// A single edge has no measurable speed. For sustained motion, estimate the
// time per degree from actual HID transitions (including skipped degrees).
// The position never extrapolates beyond the newest confirmed measurement.
typedef struct {
 double position,velocity,omega,last;
 double edge,prior,rate,quantum,quick;
 int direction,count;
 struct { double dt,distance; } history[5];
} Sweep;
static double sweepStep(Sweep *s,double target,double now){
 double dt=now-s->last;s->last=now;
 if(dt>.16||dt<0){*s=(Sweep){.position=target,.last=now};return target;}
 double e=s->position-target;
 if(!e){s->velocity=0;return target;}
 if(dt==0)return s->position;
 if(s->quick>0&&e<0){
  // Catch up against the latest *measured* position only. A 13 Hz
  // report can advance several degrees before the next 120 Hz frame.
  double remain=exp(-s->quick*dt);
  double gap=-e*remain;
  if(gap<.012)gap=0;
  s->velocity=s->quick*gap;
  return s->position=target-gap;
 }
 if(s->rate>0){
  // Constant speed through the usual time of the next edge, followed
  // by a short, continuous deceleration in the final part of the gap.
  double v=s->rate,gap=fabs(e),brake=fmax(.12*s->quantum,v*.007),tail=2*brake/v;
  double left=gap>=brake?tail+(gap-brake)/v:tail*sqrt(gap/brake);
  double t=fmax(0,left-dt);
  double rest=t>=tail?brake+(t-tail)*v:brake*(t/tail)*(t/tail);
  rest=fmin(gap,rest);
  if(rest<.001)rest=0;
  s->velocity=rest?copysign(v*fmin(1,t/tail),-e):0;
  return s->position=target+copysign(rest,e);
 }
 if(e*s->velocity>0)s->velocity=0;
 double omega=s->omega;
 double b=s->velocity+omega*e,k=exp(-omega*dt);
 double next=target+(e+b*dt)*k;
 double speed=(s->velocity-omega*b*dt)*k;
 if((next-target)*e<=0||(fabs(next-target)<.009&&fabs(speed)<.8)){
  next=target;speed=0;
 }
 s->velocity=speed;s->position=next;
 return next;
}
static void steer(Sweep *s,double target,double now){
 double delta=target-s->position;
 double step=target-(s->direction?s->prior:s->position);
 int sign=step>0?1:-1;
 double elapsed=now-s->edge;
 // Rising steps only. Do not spend the ordinary slow settling time
 // closing a multi-degree gap. Never carry the fast path into a reversal.
 double speed=s->direction>0&&elapsed>0&&elapsed<.14?step/elapsed:0;
 s->quick=0;
 if(delta>0&&step>=3.0){
  s->quick=155+90*smooth((fmax(speed,step/.070)-62)/115);
  s->quick=fmax(185.,s->quick);
 }
 if(now-s->last>.12){s->velocity=0;s->last=now-1./120.;}
 if(delta*s->velocity<0)s->velocity=0;
 if(s->direction!=sign||elapsed>.31||elapsed<=0||delta*sign<=0||fabs(step)>5){
  s->count=0;s->rate=0;s->velocity=0;
  s->omega=fabs(delta)<.85?57:34+100*smooth((fabs(delta)-1)/1.6);
 }else{
  int n=s->count;
  if(n==5){memmove(s->history,s->history+1,4*sizeof(s->history[0]));n--;}
  s->history[n].dt=elapsed;s->history[n].distance=fabs(step);s->count=n+1;
  double sum=0,dist=0;int samples=0;
  for(int i=n;i>=0;i--){
   sum+=s->history[i].dt;dist+=s->history[i].distance;samples++;
   if(n-i>=1&&sum>.155)break;
  }
  double quantum=s->quantum=fmin(1.,fmax(.1,dist/samples));
  double period=fmin(.235,fmax(1./300,quantum*sum/dist)),v=quantum/period;
  // Soft phase correction compensates for timer quantization. Bound
  // catch-up time if the user accelerates out of a very slow glide.
  // Scale phase correction with measured cadence, avoiding a binary
  // speed switch when adjacent reports arrive at uneven intervals.
  double rising=sign>0?smooth((v-55)/60):0;
  double gap=fabs(delta),error=gap-((1.10-.12*rising)*quantum+v*(.0105-.0068*rising));
  double command=fmin(1.7*v,fmax(.25*v,v+error/fmax(.048,period*1.55)));
  s->rate=s->rate>0?s->rate+(command-s->rate)*(1-exp(-elapsed/.017)):command;
  s->rate=fmax(s->rate,fmax(gap/fmin(.24,fmax(.043,1.4*period)),(gap-quantum)/.034));
 }
 s->direction=sign;s->prior=target;s->edge=now;
}
static Sweep path;
static NSInteger preferredHz(NSScreen *screen){
 return MIN(120,MAX(60,screen.maximumFramesPerSecond));
}
static BOOL bench;
static int presented,frameCount,slowGaps;
static double gpuIngest,gpuDraw;
static int nbIngest,nbDraw;
static void measureGPU(id<MTLCommandBuffer> cb,BOOL draw){
 if(!bench)return;
 [cb addCompletedHandler:^(id<MTLCommandBuffer> b){
  double ms=1000*(b.GPUEndTime-b.GPUStartTime);
  dispatch_async(dispatch_get_main_queue(),^{
   if(draw){gpuDraw+=ms;nbDraw++;}else{gpuIngest+=ms;nbIngest++;}
  });
 }];
}
static double firstTile,lastTile,firstTick,lastTick,linkFirst,linkLast,linkNominal;
static int clockStarts;
static double tickCost,guardCost,presentCost,ingestCost,peakTick;
static int ticksTimed;
static void tally(double now){
 if(!bench||now<=0||now<=lastTile)return;
 if(!presented)firstTile=now;
 else if(now-lastTile>.0127)slowGaps++;
 lastTile=now;presented++;
}
static void tallyFrame(void){
 double t=stamp();if(!frameCount)firstTick=t;lastTick=t;frameCount++;
}

@interface RayRenderer : NSObject
@property(strong) id<MTLDevice> device;
@property(strong) id<MTLCommandQueue> queue;
@property(strong) id<MTLRenderPipelineState> pipeline;
@property(strong) id<MTLTexture> tex;
@property(strong) CAMetalLayer *surface;
@property CVMetalTextureCacheRef cache;
@property NSUInteger updates;
-(BOOL)ingest:(CVPixelBufferRef)pixel;
-(BOOL)paint:(id<MTLTexture>)dest angle:(float)degrees drawable:(id<CAMetalDrawable>)tile;
@property BOOL waiting;
-(void)purge;
@end
static RayRenderer *renderer;
@implementation RayRenderer
-(instancetype)init{
 if(!(self=[super init]))return nil;
 _device=MTLCreateSystemDefaultDevice();
 if(!_device)return nil;
 _queue=[_device newCommandQueue];
 NSError *err=nil;
 NSString *path=[NSBundle.mainBundle pathForResource:@"Hinge" ofType:@"metal"];
 NSString *code=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&err];
 if(!code)return nil;
 id<MTLLibrary> lib=[_device newLibraryWithSource:code options:nil error:&err];
 if(!lib){NSLog(@"Projection compile failed %@",err);return nil;}
 MTLRenderPipelineDescriptor *desc=[MTLRenderPipelineDescriptor new];
 desc.vertexFunction=[lib newFunctionWithName:@"cover"];
 desc.fragmentFunction=[lib newFunctionWithName:@"fold"];
 desc.colorAttachments[0].pixelFormat=MTLPixelFormatBGRA8Unorm;
 _pipeline=[_device newRenderPipelineStateWithDescriptor:desc error:&err];
 if(!_pipeline||!_queue||CVMetalTextureCacheCreate(NULL,NULL,_device,NULL,&_cache))return nil;
 return self;
}
-(BOOL)ingest:(CVPixelBufferRef)pixel{
 if(!pixel||CVPixelBufferGetPixelFormatType(pixel)!=kCVPixelFormatType_32BGRA)return NO;
 size_t w=CVPixelBufferGetWidth(pixel),h=CVPixelBufferGetHeight(pixel);
 CVMetalTextureRef ref=NULL;
 if(CVMetalTextureCacheCreateTextureFromImage(NULL,_cache,pixel,NULL,MTLPixelFormatBGRA8Unorm,w,h,0,&ref)!=kCVReturnSuccess||!ref)return NO;
 id<MTLTexture> src=CVMetalTextureGetTexture(ref);
 if(!src){CFRelease(ref);return NO;}
 if(!_tex||_tex.width!=w||_tex.height!=h){
  MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:YES];
  desc.storageMode=MTLStorageModePrivate;desc.usage=MTLTextureUsageShaderRead;
  _tex=[_device newTextureWithDescriptor:desc];
 }
 if(!_tex){CFRelease(ref);return NO;}
 id<MTLCommandBuffer> cb=[_queue commandBuffer];
 id<MTLBlitCommandEncoder> bl=[cb blitCommandEncoder];
 if(!bl){CFRelease(ref);return NO;}
 [bl copyFromTexture:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1) toTexture:_tex destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0,0,0)];
 [bl generateMipmapsForTexture:_tex];[bl endEncoding];
 CVPixelBufferRetain(pixel);
 [cb addCompletedHandler:^(id<MTLCommandBuffer> b){CFRelease(ref);CVPixelBufferRelease(pixel);}];
 measureGPU(cb,NO);[cb commit];_updates++;return YES;
}
-(BOOL)paint:(id<MTLTexture>)dest angle:(float)degrees drawable:(id<CAMetalDrawable>)tile{
 if(!_tex||!dest)return NO;
 id<MTLCommandBuffer> cb=[_queue commandBuffer];
 MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
 pass.colorAttachments[0].texture=dest;
 pass.colorAttachments[0].loadAction=MTLLoadActionDontCare;
 pass.colorAttachments[0].storeAction=MTLStoreActionStore;
 id<MTLRenderCommandEncoder> enc=[cb renderCommandEncoderWithDescriptor:pass];
 if(!enc)return NO;
 [enc setRenderPipelineState:_pipeline];[enc setFragmentTexture:_tex atIndex:0];
 vector_float4 options={(float)dest.width,(float)dest.height,degrees,(float)eyeDistance};
 [enc setFragmentBytes:&options length:sizeof(options) atIndex:0];
 [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
 [enc endEncoding];
 if(tile){
  if(bench)[tile addPresentedHandler:^(id<MTLDrawable> d){
   double t=d.presentedTime;dispatch_async(dispatch_get_main_queue(),^{tally(t);});
  }];
  measureGPU(cb,YES);[cb presentDrawable:tile];
 }
 [cb commit];
 if(!tile){[cb waitUntilCompleted];return cb.status==MTLCommandBufferStatusCompleted;}
 return YES;
}
-(void)purge{
 _waiting=NO;[_surface removeFromSuperlayer];_surface=nil;_tex=nil;
 if(_cache)CVMetalTextureCacheFlush(_cache,0);
}
-(void)dealloc{if(_cache)CFRelease(_cache);}
@end

@interface FoldSurface : NSView
@property(strong) NSVisualEffectView *glass;
@property(strong) NSView *shading;
@property(strong) CAGradientLayer *tone,*reflection;
@property double angle;
-(void)render:(double)a;
@end
@implementation FoldSurface
-(instancetype)initWithFrame:(NSRect)rect{
 if(!(self=[super initWithFrame:rect]))return nil;
 self.wantsLayer=YES;
 _glass=[[NSVisualEffectView alloc] initWithFrame:self.bounds];
 _glass.blendingMode=NSVisualEffectBlendingModeBehindWindow;
 _glass.state=NSVisualEffectStateActive;
 _glass.material=NSVisualEffectMaterialHUDWindow;
 _glass.appearance=[NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
 [self addSubview:_glass];
 NSView *shading=[[NSView alloc] initWithFrame:self.bounds];_shading=shading;shading.wantsLayer=YES;
 [self addSubview:shading];
 _tone=[CAGradientLayer layer];_reflection=[CAGradientLayer layer];
 for(CAGradientLayer *layer in @[_tone,_reflection]){
  layer.frame=self.bounds;layer.startPoint=CGPointMake(.5,0);layer.endPoint=CGPointMake(.5,1);
  [shading.layer addSublayer:layer];
 }
 _reflection.startPoint=CGPointMake(.48,0);_reflection.endPoint=CGPointMake(.52,1);
 return self;
}
-(void)render:(double)a{
 _angle=a;
 if(_glass.hidden&&renderer.tex)return;
 NSMutableArray *tones=[NSMutableArray array],*highlights=[NSMutableArray array];
 for(int i=0;i<=16;i++){
  Optics f=optics(a,i/16.);

  [tones addObject:(__bridge id)[NSColor colorWithSRGBRed:0 green:0 blue:.002 alpha:f.shade].CGColor];
  [highlights addObject:(__bridge id)[NSColor colorWithSRGBRed:.86 green:.94 blue:1 alpha:f.glint].CGColor];
 }
 [CATransaction begin];[CATransaction setDisableActions:YES];
 _glass.maskImage=focusMask(a);_tone.colors=tones;_reflection.colors=highlights;
 [CATransaction commit];
}
@end
static BOOL glassAllowed(void){
 NSWorkspace *w=NSWorkspace.sharedWorkspace;
 return !w.accessibilityDisplayShouldReduceMotion&&!w.accessibilityDisplayShouldReduceTransparency;
}
static BOOL sessionAway;
static BOOL readyToReveal(void){
 if(suspended||sessionAway||!NSApp.protectedDataAvailable)return NO;
 NSScreen *s=builtIn();if(!s)return NO;
 CGDirectDisplayID display=[s.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
 if(!CGDisplayIsActive(display)||CGDisplayIsAsleep(display))return NO;
 NSRunningApplication *a=NSWorkspace.sharedWorkspace.frontmostApplication;
 if(!a||a.activationPolicy!=NSApplicationActivationPolicyRegular)return NO;
 NSDictionary *session=CFBridgingRelease(CGSessionCopyCurrentDictionary());
 return [session[(__bridge NSString *)kCGSessionOnConsoleKey] boolValue] &&
        [session[(__bridge NSString *)kCGSessionLoginDoneKey] boolValue];
}

// The animation clock runs only while the filtered angle is settling or in Preview.
static const double previewTime=1.85;
@interface LidReveal : NSObject
@property(strong) AnglePanel *window;
@property(strong) FoldSurface *face;
@property(strong) CADisplayLink *clock;
@property(strong) NSTimer *safety;
@property double start,called,elapsed,from,target;
@property NSInteger frames;
@property BOOL seen,previewing;
-(void)stop;
-(BOOL)play;
-(void)follow:(double)a;
@end
static LidReveal *reveal;
static void syncProjection(void);
static void stopProjection(void);
@implementation LidReveal
-(void)endFrameClock{
 [_clock invalidate];_clock=nil;
 [_safety invalidate];_safety=nil;
}
-(void)stop{
 stopProjection();[self endFrameClock];_previewing=NO;
 if(_window){
  _elapsed=stamp()-_called;
  [_window orderOut:nil];_window.contentView=nil;_face=nil;_window=nil;
  if(testing)printf("Glass dismissed after %.3fs, %ld frames, visible=%d\n",_elapsed,(long)_frames,_seen);
 }
}
-(void)showAngle:(double)a{
 if(a>=clearAt){[self stop];return;}
 if(!_window){
  NSScreen *screen=builtIn();if(!screen)return;
 _window=[[AnglePanel alloc] initWithContentRect:screen.frame
  styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
  backing:NSBackingStoreBuffered defer:NO];
 _window.opaque=NO;_window.backgroundColor=NSColor.clearColor;_window.hasShadow=NO;
 _window.ignoresMouseEvents=YES;_window.hidesOnDeactivate=NO;_window.releasedWhenClosed=NO;
 _window.excludedFromWindowsMenu=YES;_window.restorable=NO;
 _window.canBecomeVisibleWithoutLogin=NO;_window.animationBehavior=NSWindowAnimationBehaviorNone;
 _window.level=NSStatusWindowLevel-1;
 _window.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorTransient|
 NSWindowCollectionBehaviorIgnoresCycle|NSWindowCollectionBehaviorCanJoinAllApplications|NSWindowCollectionBehaviorFullScreenAuxiliary;
 _face=[[FoldSurface alloc] initWithFrame:NSMakeRect(0,0,screen.frame.size.width,screen.frame.size.height)];

  _window.contentView=_face;
  _frames=0;_seen=NO;_called=stamp();
  [_face render:a];[_window orderFrontRegardless];
 }else [_face render:a];
 syncProjection();
 _frames++;
 if(testing&&!_seen&&!bench)_seen=!!(_window.occlusionState&NSWindowOcclusionStateVisible);
}
-(void)animate{
 if(_clock)return;
 NSScreen *s=builtIn();
 if(!s){[self stop];return;}
 if(bench)clockStarts++;
 _clock=[s displayLinkWithTarget:self selector:@selector(frame:)];
 float rate=preferredHz(s);
 _clock.preferredFrameRateRange=CAFrameRateRangeMake(rate,rate,rate);
 [_clock addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
 if(!_previewing)return;
 _safety=[NSTimer timerWithTimeInterval:2.3 repeats:NO block:^(NSTimer *t){[reveal stop];}];
 [NSRunLoop.mainRunLoop addTimer:_safety forMode:NSRunLoopCommonModes];
}
-(void)frame:(CADisplayLink *)link{
 if(link!=_clock)return;
 if(bench){
  tallyFrame();
  if(frameCount==1)linkFirst=link.timestamp;
  linkLast=link.timestamp;linkNominal+=link.duration;
 }
 double t0=bench?stamp():0;
 if(suspended||sessionAway||!NSApp.protectedDataAvailable||!glassAllowed()){[self stop];return;}
 if(bench)guardCost+=stamp()-t0;
 // Use the display's timeline so callback scheduling jitter doesn't
 // modulate the angular speed. Both clocks are in uptime seconds.
 double frameTime=stamp()+fmin(1./120.,fmax(0.,link.targetTimestamp-CACurrentMediaTime()));
 double dt=fmax(0,frameTime-_start);
 if(_previewing){
  if(dt>=previewTime){[self stop];return;}
  // Preview alone sweeps down and back, resting briefly at the fold.
  double t=dt/previewTime;
  double u=t<.45?smooth(t/.45):1-smooth((t-.55)/.45);
  [self showAngle:(clearAt-.05)*(1-u)];return;
 }
 double x=sweepStep(&path,_target,fmax(path.last,frameTime));
 if(x!=_face.angle||(renderer.tex&&!renderer.surface))[self showAngle:x];
 if(x==_target&&((!path.rate&&!path.quick)||frameTime-path.edge>.095))[self endFrameClock];
 if(bench){double t=stamp()-t0;tickCost+=t;peakTick=fmax(peakTick,t);ticksTimed++;}
}
-(void)follow:(double)a{
 if(_previewing)[self stop];
 if(a>=clearAt){[self stop];return;}
 double now=stamp();
 if(!_window){
  _target=a;path=(Sweep){a,0,0,now};[self showAngle:a];return;
 }
 if(a==_target)return;
 if(!_clock){
  // Keep the cadence through a brief hold between sparse readings.
  path.position=_face.angle;path.velocity=0;path.last=now;
 }
 _target=a;steer(&path,a,now);
 if(fabs(path.position-a)<.009){[self endFrameClock];[self showAngle:a];return;}
 [self animate];
}
-(BOOL)play{
 if(!glassAllowed()||!readyToReveal())return NO;
 [self stop];_previewing=YES;_start=stamp();
 [self showAngle:(clearAt-.05)];[self animate];return _window!=nil;
}
@end

typedef struct {int b[3],n,previous,dir;double last,changed;} FoldFilter;
static FoldFilter ff;
static int filtered(FoldFilter *f,int a,double now){
 if(now-f->last>.3)*f=(FoldFilter){0};
 f->last=now;f->b[f->n++%3]=a;
 if(f->n<3)return -1;
 int x=f->b[0],y=f->b[1],z=f->b[2];
 int mid=MAX(MIN(x,y),MIN(MAX(x,y),z));
 int delta=mid-f->previous;
 // A median alone accepts alternating samples. Require a steady triple
 // for the first 1-degree edge or reversal. During a confirmed movement,
 // accept the next step when the two newest samples both support it.
 if(f->n>3&&mid<clearAt&&abs(delta)==1&&!(x==y&&y==z)){
  int prev=f->b[(f->n-2)%3];
  if(delta!=f->dir||now-f->changed>.25||prev!=mid||(a-mid)*delta<0)return f->previous;
 }
 if(f->n>3&&delta){f->dir=delta>0?1:-1;f->changed=now;}
 return f->previous=mid;
}
static BOOL shut,screenOff;
static double nextCheck;
static double previewStart=-1;
// Report 7 on the built-in las device is an Apple custom input. On this
// model it returns a little-endian centidegree value after the report ID.
// Cross-check each sample against report 1, never change the sensor mode.
typedef struct {
 int raw,last,shown,anchor,n,updates; double t,edge,move,avg,seed;
 BOOL ready,active;
} Fine;
static Fine fine;
static int fineHits,fineReads,fineMin=18000,fineMax;
static BOOL noFine;
static int readFine(int coarse){
 if(noFine)return -1;
 uint8_t bytes[8]={0};CFIndex n=sizeof bytes;
 IOReturn e=IOHIDDeviceGetReport(lid,kIOHIDReportTypeInput,7,bytes,&n);
 if(e){noFine=YES;return -1;}
 if(n!=5||bytes[0]!=7||bytes[3]||bytes[4])return -1;
 int raw=bytes[1]+256*bytes[2];
 if(raw>18000||abs(raw-coarse*100)>95)return -1;
 return raw;
}
// Filter only new sensor values. Repeated polls of the same sample must
// not be mistaken for independent confirmations. Angles here are in 0.01°.
static int precise(Fine *q,int raw,double now){
 if(raw<0){*q=(Fine){0};return -1;}
 if(!q->n||now-q->t>.30){
  *q=(Fine){.raw=raw,.last=raw,.avg=raw,.n=1,.t=now,.edge=now,.move=now,.seed=now,
            .shown=(raw+5)/10,.anchor=raw};
  return q->shown;
 }
 q->t=now;
 if(raw==q->raw&&now-q->edge<.091)return q->shown;
 q->edge=now;
 int prev=q->raw; q->raw=raw;
 int med=MAX(MIN(raw,prev),MIN(MAX(raw,prev),q->last));
 q->last=prev;q->n++;
 int d=raw-prev;
 // A corroborating whole-degree channel allows prompt fast motion;
 // small changes use a median and a quieter average while stationary.
 BOOL brisk=abs(raw-q->shown*10)>=45 && abs(d)>=12;
 int base=brisk?raw:med;
 double gap=fabs(base-q->avg);
 double mix=brisk||gap>=23?1:(gap>=9?.64:.32);
 q->avg+=mix*(base-q->avg);
 int offset=(int)llround(q->avg)-q->shown*10;
 int step=(int)llround(q->avg/10.);
 if(step!=q->shown&&abs(offset)>=8){
  // Restart only on measured movement, not the last decimal flickering
  // across a rounding boundary. Confirm a tiny change on the next sample.
  if(abs(step-q->shown)==1&&abs(raw-q->shown*10)<6)return q->shown;
  q->shown=step;q->updates++;
  q->move=now;
 }
 if(q->n>=3&&(now-q->seed>=.16||abs(raw-q->anchor)>=35))q->ready=YES;
 return q->shown;
}
// The reveal has its own motion detector. Centidegrees in, tenths out.
// A degree of *travel* over the recent window establishes movement even
// if each report is a fraction of a degree. Consistent smaller steps also
// distinguish a slow sweep from the measured ~0.2 degree noise span.
typedef struct {
 int raw,anchor,previous,target,dir,count;
 double last,change,progress;
 BOOL moving,clear;
 struct {int value; double at;} history[48];
} RevealTravel;
static RevealTravel travel;
static int effectTenths(RevealTravel *m,int raw,int quiet,double now){
 if(raw<0||quiet<0){*m=(RevealTravel){0};return -1;}
 if(!m->count||now-m->last>.30||now<m->last){
  *m=(RevealTravel){.raw=raw,.anchor=raw,.previous=raw,.target=quiet,
    .change=now,.last=now,.progress=now,.clear=quiet>=1000,.count=1};
  m->history[0].value=raw;m->history[0].at=now;
  return quiet;
 }
 m->last=now;
 int delta=raw-m->raw;
 if(delta){
  int direction=delta>0?1:-1;
  BOOL trend=direction==m->dir&&abs(raw-m->previous)>=20&&now-m->change<.26;
  m->dir=direction;m->previous=m->raw;m->raw=raw;m->change=now;
  if(trend||abs(delta)>=22)m->progress=now;
  if(trend&&abs(raw-m->anchor)>=20)m->moving=YES;
 }
 // Recent range, ignoring duplicated polls of the same sample.
 int lo=raw,hi=raw;
 for(int i=0;i<MIN(m->count,48);i++)if(now-m->history[i].at<=.30){
  lo=MIN(lo,m->history[i].value);hi=MAX(hi,m->history[i].value);
 }
 if(delta){
  int idx=m->count%48;m->history[idx].value=raw;m->history[idx].at=now;
  m->count++;
 }
 BOOL degree=hi-lo>=100;
 if(!m->moving&&(degree||abs(raw-m->anchor)>=23)){
  m->moving=YES;m->progress=now;
 }
 // Never smooth a moving target. Ease only between the measured targets
 // on the display link. Switch back to the quiet path after a steady hold.
 if(m->moving&&!degree&&hi-lo<=21&&now-m->progress>=.30){
  m->moving=NO;m->anchor=raw;
 }
 int target=m->moving?(raw+5)/10:quiet;
 // Avoid starting and stopping ScreenCaptureKit for noise at 100 degrees.
 // Real closing movement immediately releases the clearance latch.
 if(target>=1000)m->clear=YES;
 if(m->clear&&target<1000){
  if(m->moving||raw<=9978||(!m->moving&&quiet<1000&&raw<9990))m->clear=NO;
  else target=1000;
 }
 m->target=target;
 return target;
}

static void fineHUD(Fine *q,double now,int before){
 if(!q->ready||!enabled(Angle)||suspended||screenOff||shut||sessionAway){
  q->anchor=q->shown*10;q->active=NO;return;
 }
 if(q->active&&!hud.visible){q->active=NO;q->anchor=before*10;}
 if(q->shown==before)return;
 if(q->active||abs(q->shown*10-q->anchor)>=10){
  q->active=YES;showFine(q->shown);q->anchor=q->shown*10;
 }
}

static io_service_t powerRoot;
static IONotificationPortRef lidPort;
static io_object_t lidToken;

static void setIssue(BOOL issue){
 if(streamIssue!=issue){streamIssue=issue;refreshControls();}
}
static BOOL insideRange(void){
 return reveal.window.visible&&reveal.face.angle<clearAt&&(reveal.previewing||reveal.target<clearAt)&&
        !shut&&!screenOff&&!sessionAway&&!suspended;
}
static void hidePixels(void){
 tiltBadge(100,NO);
 [CATransaction begin];[CATransaction setDisableActions:YES];
 [renderer purge];
 BOOL wasProjected=reveal.face.glass.hidden;
 reveal.face.glass.hidden=NO;reveal.face.shading.hidden=NO;
 if(wasProjected&&reveal.window)[reveal.face render:reveal.face.angle];
 [CATransaction commit];
}
static void drawableFailed(void);
static BOOL drawPixels(void){
 if(!renderer.tex||!insideRange())return NO;
 if(!renderer.surface){
  CAMetalLayer *layer=[CAMetalLayer layer];layer.device=renderer.device;
  layer.pixelFormat=MTLPixelFormatBGRA8Unorm;layer.opaque=YES;
  layer.frame=reveal.face.bounds;
  layer.contentsScale=reveal.window.backingScaleFactor;
  layer.drawableSize=CGSizeMake(round(layer.bounds.size.width*layer.contentsScale),round(layer.bounds.size.height*layer.contentsScale));
  layer.colorspace=NSColorSpace.sRGBColorSpace.CGColorSpace;
  [CATransaction begin];[CATransaction setDisableActions:YES];[reveal.face.layer addSublayer:layer];[CATransaction commit];renderer.surface=layer;
 }
 // The compositor can hold all drawables for more than a refresh interval.
 // Wait on a worker, with only one outstanding request. Select the most
 // recent angle and texture on main when a drawable actually becomes free.
 if(renderer.waiting)return YES;
 renderer.waiting=YES;
 CAMetalLayer *surface=renderer.surface;
 double t0=bench?stamp():0;
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE,0),^{
  @autoreleasepool {
   id<CAMetalDrawable> tile=[surface nextDrawable];
   dispatch_async(dispatch_get_main_queue(),^{
    if(surface!=renderer.surface)return; // A stopped stream cannot present.
    renderer.waiting=NO;
    if(bench&&t0)presentCost+=stamp()-t0;
    if(!insideRange()||!renderer.tex||!NSApp.protectedDataAvailable)return;
    if(!bench&&!testing&&(!enabled(Fold)||!accessOK||!wantsPerspective))return;
    if(!tile||![renderer paint:tile.texture angle:reveal.face.angle drawable:tile]){
     drawableFailed();return;
    }
    tiltBadge(reveal.face.angle,YES);
    if(!reveal.face.glass.hidden){reveal.face.glass.hidden=YES;reveal.face.shading.hidden=YES;}
   });
  }
 });
 return YES;
}
@interface LiveLens : NSObject<SCStreamDelegate,SCStreamOutput>
@property(strong) SCStream *stream;
@property BOOL pending;
@property NSUInteger generation;
@property BOOL failed;
-(void)request;
-(void)end;
@end
static LiveLens *lens;
static NSUInteger requests;
@implementation LiveLens
-(void)end{
 _generation++;_pending=NO;_failed=NO;
 SCStream *old=_stream;_stream=nil;
 if(old){
  [old removeStreamOutput:self type:SCStreamOutputTypeScreen error:NULL];
  [old stopCaptureWithCompletionHandler:^(NSError *err){}];
 }
 hidePixels();
}
-(void)fail{
 [self end];_failed=YES;
 if(wantsPerspective&&!testing)accessOK=CGPreflightScreenCaptureAccess();
 setIssue(YES);
}
-(void)request{
 if(_failed||_stream||_pending||!insideRange()||!mayRead())return;
 if(!CGPreflightScreenCaptureAccess()){accessOK=NO;refreshControls();return;}
 if(!renderer)renderer=[RayRenderer new];
 if(!renderer){[self fail];return;}
 _pending=YES;NSUInteger token=++_generation;requests++;
 CGDirectDisplayID screenID=[builtIn().deviceDescription[@"NSScreenNumber"] unsignedIntValue];
 CGWindowID overlayID=(CGWindowID)reveal.window.windowNumber;
 [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:NO completionHandler:^(SCShareableContent *content,NSError *error){
  dispatch_async(dispatch_get_main_queue(),^{
   if(token!=self.generation)return;
   self.pending=NO;
   if(!insideRange()||!mayRead()||reveal.window.windowNumber!=overlayID)return;
   SCDisplay *display=nil;
   for(SCDisplay *d in content.displays)if(d.displayID==screenID)display=d;
   if(!display||!CGDisplayIsBuiltin(screenID)||error){[self fail];return;}
   // Exclude the app's overlay and the glass indicator, including when
   // the HUD first appears after capture has started. Keep the panel.
   SCWindow *overlay=nil,*badge=nil,*panel=nil;
   for(SCWindow *w in content.windows){
    if(w.owningApplication.processID!=getpid())continue;
    if(w.windowID==overlayID)overlay=w;
    if(hud&&w.windowID==hud.windowNumber)badge=w;
    if(desk&&w.windowID==desk.windowNumber)panel=w;
   }
   SCContentFilter *f=nil;
   SCRunningApplication *me=overlay.owningApplication;
   if(!me)for(SCRunningApplication *item in content.applications)if(item.processID==getpid()){me=item;break;}
   if(me)f=[[SCContentFilter alloc] initWithDisplay:display excludingApplications:@[me] exceptingWindows:panel?@[panel]:@[]];
   else if(overlay&&badge)f=[[SCContentFilter alloc] initWithDisplay:display excludingWindows:@[overlay,badge]];
   if(!f){[self fail];return;}
   SCStreamConfiguration *cfg=[SCStreamConfiguration new];
   cfg.streamName=@"LidChest • Live perspective";
   cfg.width=llround(display.width*f.pointPixelScale);cfg.height=llround(display.height*f.pointPixelScale);
   cfg.pixelFormat=kCVPixelFormatType_32BGRA;
   cfg.minimumFrameInterval=CMTimeMake(1,(int32_t)preferredHz(builtIn()));cfg.queueDepth=3;
   cfg.showsCursor=NO;cfg.capturesAudio=NO;cfg.captureMicrophone=NO;
   cfg.colorSpaceName=kCGColorSpaceSRGB;
   SCStream *st=[[SCStream alloc] initWithFilter:f configuration:cfg delegate:self];
   if(![st addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:dispatch_get_main_queue() error:NULL]){[self fail];return;}
   self.stream=st;
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,3*NSEC_PER_SEC),dispatch_get_main_queue(),^{
    if(token==self.generation&&self.stream==st&&!renderer.tex)[self fail];
   });
   [st startCaptureWithCompletionHandler:^(NSError *e){
    dispatch_async(dispatch_get_main_queue(),^{
     if(token!=self.generation){if(!e)[st stopCaptureWithCompletionHandler:^(NSError *err){}];return;}
     if(e){[self fail];return;}
     if(!insideRange()||!mayRead())[self end];
    });
   }];
  });
 }];
}
-(void)stream:(SCStream *)stream didStopWithError:(NSError *)error{
 dispatch_async(dispatch_get_main_queue(),^{if(stream==self.stream)[self fail];});
}
-(void)stream:(SCStream *)st didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type{
 if(!st||st!=_stream||type!=SCStreamOutputTypeScreen||!CMSampleBufferIsValid(sample))return;
 if(!insideRange()||!NSApp.protectedDataAvailable||!enabled(Fold)||!wantsPerspective||!accessOK){[self end];return;}
 CFArrayRef a=CMSampleBufferGetSampleAttachmentsArray(sample,false);
 NSDictionary *first=a?((__bridge NSArray *)a).firstObject:nil;
 NSNumber *status=first[SCStreamFrameInfoStatus];
 if(!status||status.integerValue==SCFrameStatusIdle)return;
 if(status.integerValue==SCFrameStatusBlank||status.integerValue==SCFrameStatusSuspended||status.integerValue==SCFrameStatusStopped){[self end];return;}
 if(status.integerValue!=SCFrameStatusComplete)return;
 if(![renderer ingest:CMSampleBufferGetImageBuffer(sample)]||((!reveal.clock||(!reveal.previewing&&reveal.face.angle==reveal.target))&&!drawPixels())){[self fail];return;}
 setIssue(NO);
}
@end
static void drawableFailed(void){
 if(testing){assert(0 && "Synthetic frame failed to present");return;}
 [lens fail];
}
static void syncProjection(void){
 if(bench&&renderer.tex){assert(drawPixels());return;}
 if(testing||!wantsPerspective||!accessOK||!enabled(Fold)||!insideRange())return;
 if(!lens)lens=[LiveLens new];
 if(renderer.tex){if(!drawPixels())[lens fail];}
 else [lens request];
}
static void stopProjection(void){
 if(lens)[lens end];
}

static void resetOpening(void){
 travel=(RevealTravel){0};fine=(Fine){0};ff=(FoldFilter){0};nextCheck=0;previewStart=-1;[reveal stop];
}
static void lidChanged(BOOL closed){
 if(closed||shut!=closed)resetOpening();
 shut=closed;
}
static void clamshellEvent(void *ref,io_service_t svc,natural_t message,void *arg){
 if(message==kIOPMMessageClamshellStateChange)lidChanged((((uintptr_t)arg)&kClamshellStateBit)!=0);
}
static NSNumber *readClosed(void){
 if(!powerRoot)return nil;
 id val=CFBridgingRelease(IORegistryEntryCreateCFProperty(powerRoot,CFSTR(kAppleClamshellStateKey),NULL,0));
 return [val isKindOfClass:NSNumber.class]?val:nil;
}
static void reconcileLid(void){
 NSNumber *closed=readClosed();if(closed)lidChanged(closed.boolValue);
}

static void tryMeasured(int a,double now,int tenths){
 if(shut||screenOff||suspended||sessionAway){resetOpening();return;}
 if(!enabled(Fold)&&!reveal.previewing)return;

 int coarse=filtered(&ff,a,now);
 if(coarse<0){
  // After a wake, two matching channels are already corroboration.
  if(tenths<0||abs(tenths-10*a)>10)return;
  coarse=a;
 }
 // Report 7 has already passed bounds and a simultaneous cross-check
 // against report 1. Using an older median here would undo direct tracking.
 double angle=coarse;
 if(tenths>=0){
  if(travel.moving&&abs(tenths-10*a)<=10)angle=tenths*.1;
  else if(abs(tenths-10*coarse)<=9)angle=tenths*.1;
 }
 if(reveal.previewing){
  if(previewStart<0)previewStart=angle;
  if(fabs(previewStart-angle)<3)return;
  [reveal stop];previewStart=-1;
 }
 if(!enabled(Fold)||angle>=clearAt){
  if(reveal.window)[reveal stop];nextCheck=0;return;
 }
 if(now>=nextCheck||!reveal.window){
  if(now<nextCheck&&!reveal.window)return;
  if(!glassAllowed()||!readyToReveal()){
   [reveal stop];nextCheck=now+.15;return;
  }
  nextCheck=now+.25;
 }
 [reveal follow:angle];
}
static void tryOpening(int a,double now){tryMeasured(a,now,-1);}
static void observeLid(void){
 reveal=[LidReveal new];
 powerRoot=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOPMrootDomain"));
 if(!powerRoot){fprintf(stderr,"No clamshell service\n");return;}
 lidPort=IONotificationPortCreate(kIOMainPortDefault);
 if(!lidPort)return;
 IONotificationPortSetDispatchQueue(lidPort,dispatch_get_main_queue());
 IOReturn r=IOServiceAddInterestNotification(lidPort,powerRoot,kIOGeneralInterest,clamshellEvent,NULL,&lidToken);
 NSNumber *initial=readClosed();shut=initial.boolValue;
 printf("Clamshell listener=0x%x initial=%d fold=%d allowed=%d\n",r,initial?initial.intValue:-1,enabled(Fold),glassAllowed());
 NSNotificationCenter *workspace=NSWorkspace.sharedWorkspace.notificationCenter;
 NSNotificationCenter *local=NSNotificationCenter.defaultCenter;
 [workspace addObserverForName:NSWorkspaceScreensDidSleepNotification object:nil queue:nil usingBlock:^(NSNotification *n){
  screenOff=YES;resetOpening();reconcileLid();
 }];
 [workspace addObserverForName:NSWorkspaceScreensDidWakeNotification object:nil queue:nil usingBlock:^(NSNotification *n){screenOff=NO;resetOpening();reconcileLid();}];
 [workspace addObserverForName:NSWorkspaceSessionDidResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n){
  sessionAway=YES;resetOpening();
 }];
 [workspace addObserverForName:NSWorkspaceSessionDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n){sessionAway=NO;resetOpening();}];
 [local addObserverForName:NSApplicationProtectedDataWillBecomeUnavailableNotification object:nil queue:nil usingBlock:^(NSNotification *n){resetOpening();}];
 [local addObserverForName:NSApplicationProtectedDataDidBecomeAvailableNotification object:nil queue:nil usingBlock:^(NSNotification *n){resetOpening();}];
 [workspace addObserverForName:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil queue:nil usingBlock:^(NSNotification *n){
  if(!glassAllowed())resetOpening();
  refreshControls();
 }];
}
static void closeObserver(void){
 [reveal stop];
 if(lidToken)IOObjectRelease(lidToken);
 if(lidPort)IONotificationPortDestroy(lidPort);
 if(powerRoot)IOObjectRelease(powerRoot);
}

@interface DeskSwitch : NSSwitch
@end
@implementation DeskSwitch
-(BOOL)acceptsFirstMouse:(NSEvent *)event{return YES;}
-(BOOL)needsPanelToBecomeKey{return NO;}
@end
@interface DismissButton : NSButton
@end
@implementation DismissButton
-(BOOL)acceptsFirstMouse:(NSEvent *)event{return YES;}
-(BOOL)needsPanelToBecomeKey{return NO;}
@end
@interface DragBar : NSView
@end
@implementation DragBar
-(BOOL)acceptsFirstMouse:(NSEvent *)event{return YES;}
-(void)mouseDown:(NSEvent *)event{[self.window performWindowDragWithEvent:event];}
@end
@interface GrainMark : NSView
@end
@implementation GrainMark
-(void)drawRect:(NSRect)dirty{
 NSBezierPath *tile=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds,1,1) xRadius:9 yRadius:9];
 NSGradient *color=[[NSGradient alloc] initWithStartingColor:[NSColor colorWithSRGBRed:1 green:.67 blue:.30 alpha:1] endingColor:[NSColor colorWithSRGBRed:.70 green:.29 blue:.10 alpha:1]];
 [color drawInBezierPath:tile angle:-76];
 [NSColor.whiteColor setStroke];
 for(int n=0;n<3;n++){
  double r=3.0+3.3*n;
  NSBezierPath *ring=[NSBezierPath bezierPath];
  for(int k=0;k<=72;k++){
   double a=2*M_PI*k/72.,s=r*(1+.061*sin(3*a+.4*n)+.044*sin(5*a+.7));
   NSPoint p=NSMakePoint(15.4+.35*n+.93*s*cos(a),16.6-.3*n+s*sin(a));
   if(!k)[ring moveToPoint:p];else [ring lineToPoint:p];
  }
  [ring closePath];ring.lineWidth=1.3;[ring stroke];
 }
}
@end

@interface DeskController : NSObject<NSApplicationDelegate,NSWindowDelegate>
-(void)present;
-(void)position;
-(void)hide:(id)sender;
-(void)toggle:(NSSwitch *)sender;
-(void)preview:(id)sender;
@end
static DeskController *controls;

static NSSwitch *button[Total];
static NSImageView *marks[Total];
static NSTextField *resizeDetail,*titleDetail;
static NSButton *cross,*preview,*more;
static BOOL positioning, saveError;
static const CGFloat W=278,H=405;

static NSTextField *caption(NSView *box,NSString *text,CGFloat x,CGFloat top,CGFloat size,CGFloat weight,NSColor *color){
 NSTextField *label=[NSTextField labelWithString:text];
 label.font=[NSFont systemFontOfSize:size weight:weight];label.textColor=color;
 [label sizeToFit];[label setFrameOrigin:NSMakePoint(x,H-top-label.frame.size.height)];
 [box addSubview:label];return label;
}

@interface PresetBar : NSSegmentedControl
@end
@implementation PresetBar
-(BOOL)acceptsFirstMouse:(NSEvent *)event{return YES;}
-(BOOL)needsPanelToBecomeKey{return NO;}
@end
static NSSegmentedControl *preset;
static NSTextField *moveLabel,*endLabel,*limitLabel;
static void setLabels(void){
 preset.selectedSegment=guitar?1:0;
 moveLabel.stringValue=guitar?@"String slide":@"Lid creak";
 endLabel.stringValue=guitar?@"Muted chord":@"Wood snap";
 [moveLabel sizeToFit];[endLabel sizeToFit];
 [limitLabel setFrameOrigin:NSMakePoint(NSMaxX(endLabel.frame)+6,NSMinY(limitLabel.frame))];
 [button[Creak] setAccessibilityLabel:moveLabel.stringValue];
 [button[Snap] setAccessibilityLabel:endLabel.stringValue];
}


static NSSwitch *perspective;
static NSTextField *perspectiveHint;
static void labelPerspective(void){
 if(!perspective)return;
 perspective.state=wantsPerspective?NSControlStateValueOn:NSControlStateValueOff;
 perspective.enabled=wantsPerspective||(enabled(Fold)&&glassAllowed());
 NSString *hint=@"Uses Screen Recording access";
 if(wantsPerspective){
  if(!enabled(Fold)||!glassAllowed())hint=@"Paused with lid reveal";
  else if(!accessOK)hint=@"Allow Screen Recording";
  else if(streamIssue)hint=@"Stream unavailable";
  else hint=@"Built-in display only";
 }
 perspectiveHint.toolTip=wantsPerspective&&!accessOK?@"In System Settings → Privacy & Security → Screen & System Audio Recording, allow LidChest. If it is already allowed after an update, remove its old entry, add the copy of LidChest you installed in Applications, then quit and reopen LidChest.":nil;
 perspectiveHint.stringValue=hint;
 perspectiveHint.textColor=wantsPerspective&&(!accessOK||streamIssue)?NSColor.systemOrangeColor:NSColor.secondaryLabelColor;
}
static void warmRenderer(void){
 // Compile the pipeline once while idle, never request a stream here.
 if(testing||!wantsPerspective||!accessOK||renderer||!enabled(Fold)||!glassAllowed())return;
 renderer=[RayRenderer new];
}
static void checkAccess(void){
 if(testing||!wantsPerspective)return;
 BOOL now=CGPreflightScreenCaptureAccess();
 if(accessOK!=now){
  accessOK=now;
  if(!accessOK)stopProjection();
  else{warmRenderer();if(reveal.window)syncProjection();}
  labelPerspective();
 }
}

static void refreshControls(void){
 if(!desk)return;
 setLabels();labelPerspective();
 for(int i=0;i<Total;i++){
  button[i].state=choices[i]?NSControlStateValueOn:NSControlStateValueOff;
  button[i].enabled=i==All||choices[All];
  marks[i].contentTintColor=enabled(i)&&(i!=Resize||trustedNow)?NSColor.systemOrangeColor:NSColor.secondaryLabelColor;
 }
 preview.enabled=choices[All]&&glassAllowed();
 preview.toolTip=glassAllowed()?@"Preview folding from 100° to 0° and back":@"Preview is paused by your display accessibility settings";
 if(!glassAllowed())marks[Fold].contentTintColor=NSColor.secondaryLabelColor;
 titleDetail.stringValue=saveError?@"Couldn’t save settings":(choices[All]?@"Effects enabled":@"Effects paused");
 resizeDetail.stringValue=trustedNow?@"When resizing ends":@"Needs Accessibility access";
 resizeDetail.textColor=trustedNow?NSColor.secondaryLabelColor:NSColor.systemOrangeColor;
}
static void effectChanged(void){
 if(!enabled(Fold))resetOpening();
 if(!enabled(Angle))resetHUD();
 if(!enabled(Snap)){[snap stop];[chord stop];}
 if(!enabled(Creak))stopSlide();
 for(int j=0;j<3;j++)if(!enabled(layerKind[j]))[layers[j] stop];
 if(!testing)watch();
 refreshControls();
}
@implementation DeskController
-(void)construct{
 NSRect bounds=NSMakeRect(0,0,W,H);
 desk=[[AnglePanel alloc] initWithContentRect:bounds
  styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
  backing:NSBackingStoreBuffered defer:NO];
 desk.title=@"LidChest controls";desk.opaque=NO;desk.backgroundColor=NSColor.clearColor;
 desk.hasShadow=YES;desk.hidesOnDeactivate=NO;desk.releasedWhenClosed=NO;
 desk.excludedFromWindowsMenu=YES;desk.restorable=NO;desk.animationBehavior=NSWindowAnimationBehaviorNone;
 desk.level=CGWindowLevelForKey(kCGDesktopIconWindowLevelKey)+1;
 desk.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|
  NSWindowCollectionBehaviorStationary|NSWindowCollectionBehaviorIgnoresCycle|
  NSWindowCollectionBehaviorFullScreenNone;
 desk.delegate=self;
 NSGlassEffectView *glass=[[NSGlassEffectView alloc] initWithFrame:bounds];
 glass.style=NSGlassEffectViewStyleRegular;glass.cornerRadius=26;
 NSView *face=[[NSView alloc] initWithFrame:bounds];
 [face addSubview:[[GrainMark alloc] initWithFrame:NSMakeRect(16,H-49,32,32)]];
 caption(face,@"LidChest",56,13,16,NSFontWeightBold,NSColor.labelColor);
 titleDetail=caption(face,@"Effects enabled",56,34,11,NSFontWeightMedium,NSColor.secondaryLabelColor);
 [titleDetail setFrameSize:NSMakeSize(170,16)];
 DragBar *drag=[[DragBar alloc] initWithFrame:NSMakeRect(0,H-62,W-78,62)];
 drag.toolTip=@"Drag to move LidChest";
 [face addSubview:drag];
 cross=[[DismissButton alloc] initWithFrame:NSMakeRect(W-44,H-46,26,26)];
 cross.bordered=NO;cross.title=@"";cross.imagePosition=NSImageOnly;
 cross.image=[[NSImage imageWithSystemSymbolName:@"xmark.circle.fill" accessibilityDescription:@"Close panel"] imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:17 weight:NSFontWeightRegular]];
 cross.contentTintColor=NSColor.secondaryLabelColor;cross.target=self;cross.action=@selector(hide:);
 cross.toolTip=@"Close controls. Open LidChest again to show them.";
 [cross setAccessibilityLabel:@"Close LidChest controls"];
 [face addSubview:cross];
 more=[[DismissButton alloc] initWithFrame:NSMakeRect(W-75,H-46,26,26)];
 more.bordered=NO;more.title=@"";more.imagePosition=NSImageOnly;
 more.image=[[NSImage imageWithSystemSymbolName:@"ellipsis.circle" accessibilityDescription:@"More options"] imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:17 weight:NSFontWeightRegular]];
 more.contentTintColor=NSColor.secondaryLabelColor;more.target=self;more.action=@selector(options:);
 more.toolTip=@"Window sound access, audio credits and Quit";
 [more setAccessibilityLabel:@"More options"];
 [face addSubview:more];

 preset=[[PresetBar alloc] initWithFrame:NSMakeRect(17,H-99,W-34,30)];
 preset.segmentCount=2;preset.trackingMode=NSSegmentSwitchTrackingSelectOne;
 preset.segmentStyle=NSSegmentStyleRounded;
 [preset setLabel:@"Wood" forSegment:0];[preset setLabel:@"Fret Slide" forSegment:1];
 [preset setImage:[NSImage imageWithSystemSymbolName:@"tree" accessibilityDescription:nil] forSegment:0];
 [preset setImage:[NSImage imageWithSystemSymbolName:@"guitars" accessibilityDescription:nil] forSegment:1];
 for(int k=0;k<2;k++)[preset setWidth:113 forSegment:k];
 [preset setAccessibilityLabel:@"Lid sound"];
 preset.target=self;preset.action=@selector(pick:);[face addSubview:preset];

 NSArray *names=@[@"All effects",@"Lid creak",@"Wood snap",@"Angle display",@"Window resize",@"Lid reveal"];
 NSArray *icons=@[@"power",@"waveform",@"bolt.fill",@"angle",@"macwindow",@"rectangle.bottomhalf.inset.filled"];
 int rows[]={126,172,209,246,286,331};
 for(int i=0;i<Total;i++){
  CGFloat y=H-rows[i];
  NSImage *symbol=[NSImage imageWithSystemSymbolName:icons[i] accessibilityDescription:nil];
  if(!symbol)symbol=[NSImage imageWithSystemSymbolName:@"ruler" accessibilityDescription:nil];
  NSImageView *image=[NSImageView imageViewWithImage:[symbol imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:14 weight:NSFontWeightMedium]]];
  marks[i]=image;image.frame=NSMakeRect(21,y-11,21,22);
  image.contentTintColor=i==All?NSColor.labelColor:NSColor.secondaryLabelColor;
  [face addSubview:image];
  NSTextField *name=caption(face,names[i],51,rows[i]-9-(i==Resize?7:0),13,i==All?NSFontWeightSemibold:NSFontWeightMedium,NSColor.labelColor);
  if(i==Fold){
   preview=[[DismissButton alloc] initWithFrame:NSMakeRect(130,y-12,76,24)];
   preview.title=@"Preview";preview.bezelStyle=NSBezelStyleRounded;preview.controlSize=NSControlSizeSmall;
   preview.font=[NSFont systemFontOfSize:11 weight:NSFontWeightMedium];
   preview.target=self;preview.action=@selector(preview:);
   [preview setAccessibilityLabel:@"Preview lid reveal"];
   [face addSubview:preview];
  }
  if(i==Creak)moveLabel=name;
  if(i==Snap)endLabel=name;
  if(i==Snap)limitLabel=caption(face,@"131°",NSMaxX(name.frame)+5,rows[i]-8,12,NSFontWeightRegular,NSColor.secondaryLabelColor);
  if(i==Resize){
   resizeDetail=caption(face,@"Needs Accessibility access",51,rows[i]+1,11,NSFontWeightRegular,NSColor.secondaryLabelColor);
   [resizeDetail setFrameSize:NSMakeSize(168,16)];
  }
  NSSwitch *sw=[[DeskSwitch alloc] initWithFrame:NSZeroRect];button[i]=sw;
  sw.controlSize=i==All?NSControlSizeRegular:NSControlSizeSmall;[sw sizeToFit];
  NSSize sz=sw.intrinsicContentSize;
  sw.frame=NSMakeRect(round(W-43-sz.width/2),round(y-sz.height/2),sz.width,sz.height);
  sw.tag=i;sw.target=self;sw.action=@selector(toggle:);
  [sw setAccessibilityLabel:names[i]];
  if(i==Fold)sw.toolTip=@"Follow the lid in both directions. Fully clear at 100°.";
  if(i==Resize)sw.toolTip=@"This preference takes effect when LidChest has Accessibility access.";
  [face addSubview:sw];
 }

 CGFloat gy=H-376;
 NSImage *angleMark=[NSImage imageWithSystemSymbolName:@"perspective" accessibilityDescription:nil]?:[NSImage imageWithSystemSymbolName:@"viewfinder" accessibilityDescription:nil];
 NSImageView *icon=[NSImageView imageViewWithImage:[angleMark imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:14 weight:NSFontWeightMedium]]];
 icon.frame=NSMakeRect(21,gy-11,21,22);icon.contentTintColor=NSColor.secondaryLabelColor;[face addSubview:icon];
 caption(face,@"Live perspective",51,360,13,NSFontWeightMedium,NSColor.labelColor);
 perspectiveHint=caption(face,@"Uses Screen Recording access",51,377,10.5,NSFontWeightRegular,NSColor.secondaryLabelColor);
 [perspectiveHint setFrameSize:NSMakeSize(164,16)];
 perspective=[[DeskSwitch alloc] initWithFrame:button[Fold].frame];
 perspective.controlSize=NSControlSizeSmall;
 [perspective setFrameOrigin:NSMakePoint(NSMinX(button[Fold].frame),round(gy-perspective.frame.size.height/2))];
 perspective.target=self;perspective.action=@selector(live:);
 [perspective setAccessibilityLabel:@"Live perspective"];
 perspective.toolTip=@"Requests Screen Recording access for the built-in display. Frames stay in memory while the lid effect or Preview is active. The cursor and click targets don’t move.";
 [face addSubview:perspective];

 for(NSNumber *top in @[@148]){
  NSBox *line=[[NSBox alloc] initWithFrame:NSMakeRect(20,H-top.intValue,W-40,1)];
  line.boxType=NSBoxSeparator;[face addSubview:line];
 }
 glass.contentView=face;desk.contentView=glass;
}
-(void)position{
 if(!desk)return;
 NSScreen *s=builtIn()?:NSScreen.mainScreen;
 if(!s)return;
 NSRect f=s.visibleFrame;
 NSString *str=saved[@"Corner"];
 NSPoint pos=NSMakePoint(NSMinX(f)+24,NSMaxY(f)-H-24);
 if([str isKindOfClass:NSString.class])pos=NSPointFromString(str);
 pos.x=round(MAX(NSMinX(f)+6,MIN(pos.x,NSMaxX(f)-W-6)));
 pos.y=round(MAX(NSMinY(f)+6,MIN(pos.y,NSMaxY(f)-H-6)));
 positioning=YES;[desk setFrameOrigin:pos];positioning=NO;
}
-(void)windowDidMove:(NSNotification *)note{
 if(!positioning&&desk.visible && note.object==desk){
  saveError=!savePreferences(NSStringFromPoint(desk.frame.origin));
  refreshControls();
 }
}
-(void)present{
 checkAccess();if(!desk)[self construct];
 if(!desk.visible)[self position];
 refreshControls();[desk orderFrontRegardless];
 if(testing)printf("Desktop controls visible=%d level=%ld frame=%s key=%d\n",desk.visible,(long)desk.level,NSStringFromRect(desk.frame).UTF8String,desk.keyWindow);
}
-(void)pick:(NSSegmentedControl *)sender{
 BOOL want=sender.selectedSegment==1;
 if(guitar==want)return;
 [snap stop];[chord stop];stopSlide();
 for(int i=0;i<3;i++)if(layerKind[i]==Creak)[layers[i] stop];
 guitar=want;
 motionAudio=(Gesture){.prev={-1,-1,-1}};
 saveError=!savePreferences(nil);
 refreshControls();
}
-(void)live:(NSSwitch *)sender{
 if(!sender.enabled)return;
 wantsPerspective=sender.state==NSControlStateValueOn;
 streamIssue=NO;
 saveError=!savePreferences(nil);
 if(!wantsPerspective){stopProjection();accessOK=NO;}
 else if(!testing){
  accessOK=CGPreflightScreenCaptureAccess();
  if(!accessOK)accessOK=CGRequestScreenCaptureAccess();
  if(accessOK){warmRenderer();if(reveal.window)syncProjection();}
 }
 refreshControls();
}

-(void)preview:(id)sender{
 checkAccess();
 if(choices[All]&&glassAllowed()){
  if(!reveal)reveal=[LidReveal new];
  previewStart=-1;[reveal play];
 }
}
-(void)toggle:(NSSwitch *)sender{
 if(sender.tag<0||sender.tag>=Total||!sender.enabled)return;
 choices[sender.tag]=sender.state==NSControlStateValueOn;
 saveError=!savePreferences(nil);effectChanged();
}
-(void)options:(NSButton *)sender{
 NSMenu *menu=[NSMenu new];
 NSMenuItem *access=[menu addItemWithTitle:@"Enable Window Sounds…" action:@selector(requestResize:) keyEquivalent:@""];
 access.target=self;
 NSMenuItem *credits=[menu addItemWithTitle:@"Audio Credits" action:@selector(credits:) keyEquivalent:@""];
 credits.target=self;
 [menu addItem:NSMenuItem.separatorItem];
 NSMenuItem *exitItem=[menu addItemWithTitle:@"Quit LidChest" action:@selector(terminate:) keyEquivalent:@"q"];
 exitItem.target=NSApp;
 [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,0) inView:sender];
}
-(void)requestResize:(id)sender{
 if(testing)return;
 if(!AXIsProcessTrusted())askForWindowSounds("--enable-window-sounds",AXIsProcessTrustedWithOptions);
 choices[Resize]=YES;saveError=!savePreferences(nil);effectChanged();
}
-(void)credits:(id)sender{
 NSURL *url=[NSBundle.mainBundle URLForResource:@"Audio-Credits" withExtension:@"txt"];
 if(url)[NSWorkspace.sharedWorkspace openURL:url];
}
-(void)hide:(id)sender{[desk orderOut:nil];}
-(BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible{
 [self present];return NO;
}
-(BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app{return NO;}
@end


static void renderMotion(Event e, double now){
 if(e.crack&&enabled(Snap))playSnap();else if(e.dir)creak(e);
 if(guitar)decaySlide(now);
}

// At rest poll at 25 Hz, or 60 Hz within the reveal range. Switch to a
// common-mode 120 Hz timer for the burst. Audio retains 40 ms samples. The HUD follows the filtered tenths.
static NSTimer *lidTimer;
static double fastUntil,lastCueSample;
static int priorAngle=-1;
static BOOL fast,testingPoll,armedPoll;
static int actualReads;
static double firstRead,lastRead;
static void pollLid(void);
static void paceLid(BOOL moving){
 BOOL armed=!moving&&!suspended&&!screenOff&&!sessionAway&&!shut&&enabled(Fold)&&
            (priorAngle<0||priorAngle<=101);
 if(lidTimer&&moving==fast&&armed==armedPoll)return;
 armedPoll=armed;
 fast=moving;[lidTimer invalidate];
 lidTimer=[NSTimer timerWithTimeInterval:moving?1./120.:(armed?1./60.:.04) repeats:YES block:^(NSTimer *t){pollLid();}];
 lidTimer.tolerance=moving?.00025:(armed?.0007:.003);
 [NSRunLoop.mainRunLoop addTimer:lidTimer forMode:NSRunLoopCommonModes];
}

static void pollLid(void){
 if(suspended)return;
 uint8_t b[8]={0};CFIndex n=sizeof b;
 IOReturn r=IOHIDDeviceGetReport(lid,kIOHIDReportTypeInput,1,b,&n);
 int a=b[1]+256*(b[2]&1);
 if(r || n<3 || b[0]!=1 || a>180){
  if(!errors){resetOpening();resetHUD();stopSlide();}
  if(!errors)fprintf(stderr,"Read error %x length %ld id %d angle %d\n",r,n,b[0],a);
  if(++errors==60){[lidTimer invalidate];startupFailure(5,@"macOS stopped returning valid lid readings. Reopen LidChest to try again.");[NSApp terminate:nil];}
  return;
 }
 errors=0;
 if(testingPoll&&!logged) printf("First report %02x %02x %02x = %d degrees\n",b[0],b[1],b[2],a);
 logged=YES;
 double now=stamp();
 BOOL allowed=testingPoll||((enabled(Fold)||enabled(Angle))&&!screenOff&&!sessionAway&&!shut);
 int raw=allowed?readFine(a):-1;
 int before=fine.shown;
 int quiet=precise(&fine,raw,now);
 int previousTarget=travel.target;
 int tenths=effectTenths(&travel,raw,quiet,now);
 if(testingPoll){
  if(!actualReads)firstRead=now;
  actualReads++;lastRead=now;
  if(raw>=0){fineReads++;fineMin=MIN(fineMin,raw);fineMax=MAX(fineMax,raw);if(raw%100)fineHits++;}
  return;
 }
 if(allowed&&priorAngle>=0&&(a!=priorAngle||(tenths>=0&&tenths!=previousTarget&&(fine.ready||travel.moving))))fastUntil=now+.46;
 priorAngle=a;
 paceLid(now<fastUntil&&allowed);
 tryMeasured(a,now,tenths);
 if(raw>=0)fineHUD(&fine,now,before);
 if((fast||armedPoll)&&now-lastCueSample<.037)return;
 lastCueSample=now;
 Event e=update(&state,a,now);
 if(raw<0&&enabled(Angle)&&!shut&&!screenOff&&!sessionAway)trackAngle(&state,now);
 renderMotion(e,now);


}
static BOOL askForWindowSounds(const char *flag,Boolean (*check)(CFDictionaryRef)){
 if(!flag || strcmp(flag,"--enable-window-sounds"))return NO;
 NSDictionary *options=@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES};
 check((__bridge CFDictionaryRef)options);
 return YES;
}

static int startupFailure(int code,NSString *message){
 if(testingPoll||testing){fprintf(stderr,"%s\n",message.UTF8String);return code;}
 NSAlert *alert=[NSAlert new];
 alert.messageText=@"LidChest can’t read the lid sensor";
 alert.informativeText=message;
 [alert addButtonWithTitle:@"Quit"];
 [NSApp activate];
 [alert runModal];
 return code;
}

#ifdef LIDCHEST_TESTS
#include "../Tests/Checks.inc"
#endif
int main(int argc,char **argv){@autoreleasepool{
#ifdef LIDCHEST_TESTS
 if(argc==2&&!strcmp(argv[1],"--check")){
  testing=YES;testTracking();testCadence();testFine();fastRates();testOnboarding();
  assert(fastSweepModel(150,13.5)<.043&&fastSweepModel(150,120)<.014);
  assert(!wantsPerspective&&!requests);
  Motion m={0};int hits=0;
  int trace[]={108,108,108,133,108,108,110,115,125,130,131,131,131,130,132,131,131,121,117,120,125,131,131,119,112,104,102,102,109,115,120,130,131,131,131};
  for(int i=0;i<sizeof(trace)/sizeof(int);i++){Event e=update(&m,trace[i],2+i*.04);assert(e.crack==(i==11||i==33));hits+=e.crack;}
  assert(hits==2);puts("PASS motion, 131-degree trigger, rearm, privacy defaults and permission routing");return 0;
 }
#endif
 setbuf(stdout,NULL);
 [NSApplication sharedApplication];
 [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

#ifdef LIDCHEST_TESTS
 if(argc==2&&!strcmp(argv[1],"--test-fine")){testing=YES;testFine();testFineDisplay();testFastOpen();return 0;}
 if(argc==2&&!strcmp(argv[1],"--test-glide")){testing=YES;testTracking();testCadence();testCycle();return 0;}
 if(argc==2&&!strcmp(argv[1],"--test-projection")){
  [NSApp finishLaunching];testProjection();return 0;
 }
 if(argc==2&&!strcmp(argv[1],"--test-fold")){testing=YES;testCycle();observeLid();spin(.16);assert(lidToken&&readClosed()&&!reveal.window);testClamshell();closeObserver();return 0;}
 if(argc==2&&!strcmp(argv[1],"--test-hud")){testHUD();return 0;}
 if(argc==2&&!strcmp(argv[1],"--test-onboarding")){testOnboarding();return 0;}
#endif
 BOOL requested=askForWindowSounds(argc==2?argv[1]:NULL,AXIsProcessTrustedWithOptions);
 if(requested && [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier].count>1){
  // Keep the one-shot instance alive for the asynchronous system request.
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:12]];
  return 0;
 }
 snap=[[NSSound alloc] initWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Break" ofType:@"wav"] byReference:NO];
 snap.volume=.92;
 strings=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Slides" ofType:@"pcm"]];
 chord=[[NSSound alloc] initWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Chord" ofType:@"wav"] byReference:NO];
 chord.volume=.82;
 bank=[NSData dataWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Timber" ofType:@"pcm"]];
 controls=[DeskController new];
#ifdef LIDCHEST_TESTS
 if(argc==2&&(!strcmp(argv[1],"--test-controls")||!strcmp(argv[1],"--verify-controls"))){testControls(!strcmp(argv[1],"--verify-controls"));return 0;}
 if(argc==2&&!strcmp(argv[1],"--audition")){audition();return 0;}
 if(argc==2 && !strcmp(argv[1],"--test")){testOnboarding();testWood();testResize();snap.volume=0;chord.volume=0;testSnap();testGuitar();return 0;}
 testingPoll=argc==2&&!strcmp(argv[1],"--test-sampling");
#endif
 if(!testingPoll&&[NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier].count>1)return 0;
 settings=[[[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"LidChest" isDirectory:YES] URLByAppendingPathComponent:@"Controls.plist"];
 if(!testingPoll){loadPreferences();checkAccess();}
 printf("Display cap %ld Hz, perspective preference %d, screen access preflight %d\n",(long)preferredHz(builtIn()),wantsPerspective,accessOK);
 printf("Active preset %s\n",guitar?"Fret Slide":"Wood");
 NSApp.delegate=controls;
 NSMutableDictionary *m=CFBridgingRelease(IOServiceMatching("AppleSPUHIDDevice"));
 m[@"IOPropertyMatch"]=@{@"Product":@"las",@"PrimaryUsagePage":@32,@"PrimaryUsage":@138,@"Built-In":@YES};
 io_service_t service=IOServiceGetMatchingService(kIOMainPortDefault,(__bridge_retained CFDictionaryRef)m);
 if(!service)return startupFailure(2,@"This Mac does not expose a compatible built-in lid angle sensor. LidChest requires a supported Apple silicon MacBook.");
 lid=IOHIDDeviceCreate(NULL,service);
 IOObjectRelease(service);
 if(!lid)return startupFailure(3,@"The built-in lid angle sensor is unavailable. Reopen LidChest to try again.");
 IOReturn r=IOHIDDeviceOpen(lid,kIOHIDOptionsTypeNone);
 printf("LAS open 0x%x\n",r);
 if(r){CFRelease(lid);return startupFailure(4,@"macOS denied access or the sensor is busy. No system settings were changed.");}
#ifdef LIDCHEST_TESTS
 if(testingPoll){
  testing=YES;paceLid(YES);spin(1.05);[lidTimer invalidate];
  printf("LAS successful reads %d in %.3f s, effective %.2f/s; input only, no screen request\n",actualReads,lastRead-firstRead,(actualReads-1)/MAX(.001,lastRead-firstRead));
  printf("Fine reports %d, non-integer %d, range %.2f..%.2f, filtered %.1f, %d updates\n",fineReads,fineHits,fineMin*.01,fineMax*.01,fine.shown*.1,fine.updates);
  IOHIDDeviceClose(lid,0);CFRelease(lid);return actualReads>65?0:5;
 }
#endif
 observeLid();
 pollLid();
 NSNotificationCenter *nc=NSWorkspace.sharedWorkspace.notificationCenter;
 [nc addObserverForName:NSWorkspaceWillSleepNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){suspended=YES;fastUntil=0;priorAngle=-1;paceLid(NO);resetOpening();reconcileLid();resetHUD();[snap stop];[chord stop];stopSlide();watch();state=(Motion){.latched=state.latched};for(int j=0;j<3;j++)[layers[j] stop];}];
 [nc addObserverForName:NSWorkspaceDidWakeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){resetHUD();state=(Motion){.latched=state.latched};suspended=NO;screenOff=NO;resetOpening();reconcileLid();watch();}];
 paceLid(NO);
 [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){resetOpening();resetHUD();[controls position];}];

 if(testing)printf("AX trusted %d\n",AXIsProcessTrusted());
 watch();
 [nc addObserverForName:NSWorkspaceDidActivateApplicationNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n){watch();}];
 [NSTimer scheduledTimerWithTimeInterval:4 repeats:YES block:^(NSTimer *t){watch();if(wantsPerspective)checkAccess();}];
 if(!requested)[controls present];
 [NSApp run];
 closeObserver();
 IOHIDDeviceClose(lid,0); CFRelease(lid);
 return 0;
}}
