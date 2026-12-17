// SPDX-License-Identifier: MIT
// Compiled only in the separate validation build. Tests use the file-local production paths.
static void audition(void){
 assert(bank.length==takes*clip*2);
 Gesture g={.prev={-1,-1,-1}};
 NSMutableData *out=[NSMutableData dataWithLength:rate*5*sizeof(int16_t)];
 int16_t *samples=out.mutableBytes;
 for(int k=0;k<3;k++){
  int dir=k==0?1:k==1?-1:0;
  for(int j=0;j<(dir?18:3);j++){
   double t=.05+1.82*k+j*(dir?.08:.36);
   double v=sin(M_PI*(j+1)/20.);
   NSData *data=segment(&g,dir,v,t);
   const int16_t *s=(const int16_t *)((const char *)data.bytes+44);
   int index=lrint(rate*t);
   for(int n=0;n<frames;n++){
    int q=samples[index+n]+s[n];
    assert(abs(q)<10000);samples[index+n]=q;
   }
  }
 }
 for(int k=0;k<3;k++){
  int last=-1;
  for(int j=0;j<80;j++){
   int new=choose(k*6,k==2?4:6,last);assert(new!=last);last=new;
  }
 }
 assert(fwrite(out.bytes,1,out.length,stdout)==out.length);
}

static void testWood(void){
 Motion m={0};
 double t=1;
 int rest[]={120,27,120,119,120,121,120,119,121,120,75,120,120,120,120};
 for(int i=0;i<15;i++){Event e=update(&m,rest[i],t+=.04);assert(!e.dir);}
 t+=2;
 for(int i=0;i<8;i++){Event e=update(&m,7,t+=.04);assert(!e.dir);}

 for(int dir=1;dir>=-1;dir-=2){
  int sounds=0;
  double last=0;
  for(int i=0;i<32;i++){
   int x=dir==1?7+i*3:100-i*3;
   Event e=update(&m,x,t+=.04);
   if(e.dir){assert(e.dir==dir);sounds++;last=t;assert(creak(e));}

   [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.04]];
  }
  assert(sounds>10);
  double stop=t;
  for(int i=0;i<16;i++){
   Event e=update(&m,dir==1?100:7,t+=.04);
   if(e.dir)last=t;

  }
  assert(last+.12-stop<.17);
  printf("dir %d events %d tail %.0f ms\n",dir,sounds,1000*(last+.12-stop));
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.65]];
 }

 for(int i=0;i<100;i++)@autoreleasepool{assert(wood(i%2?1:-1,i/99.));}
 assert(woodPeak>400&&woodPeak*3<32767);
 printf("PASS wood peak %d mixed ceiling %d/32767, jitter, spike, resume, both directions\n",woodPeak,woodPeak*3);
}

static void testSnap(void){
 Motion m={0};double t=2;int hits=0;
 int trace[]={108,108,108,133,108,108,110,115,125,130,131,131,131,130,132,131,131,121,117,120,125,131,131,119,112,104,102,102,109,115,120,130,131,131,131};
 for(int i=0;i<sizeof(trace)/sizeof(int);i++){
  Event e=update(&m,trace[i],t+=.04);
  assert(e.crack==(i==11||i==33));hits+=e.crack;
 }
 assert(hits==2);
 t+=5;int wake[]={118,118,118,121,124,126,130,130,130,127,126,124,125,126,127,125,120,115,110,105,100,100,130,130,130};
 for(int i=0;i<sizeof(wake)/sizeof(int);i++)assert(!update(&m,wake[i],t+=.04).crack);
 assert(snap.duration>.50&&snap.duration<.85&&playSnap());
 assert(!creak((Event){1,.6}));
 [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:snap.duration+.3]];
 assert(!snap.playing);
 puts("PASS snap playback, wood duck, threshold 131, rearm 105, jitter, spike, hold, closing, resume");
}

static void testResize(void){
 after=1;
 assert(!acceptResize(.1)&&acceptResize(1.1)&&!acceptResize(1.12)&&acceptResize(1.5));
 suspended=YES;assert(!acceptResize(2));suspended=NO;
 assert(creak((Event){0,0}));
 [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.18]];
 printf("PASS resize suppression, debounce, rub playback\n");
}

static void spin(double seconds){
 [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static void testHUD(void){
 NSWorkspace *ws=NSWorkspace.sharedWorkspace;
 pid_t before=ws.frontmostApplication.processIdentifier;
 Motion m={0};double t=1;
 int rest[]={104,104,104,105,104,105,104,131,104,104,103,104,104};
 for(int i=0;i<13;i++){update(&m,rest[i],t+=.04);trackAngle(&m,t);assert(!hud.visible);}
 assert(builtIn());
 for(int i=0;i<9;i++){
  update(&m,104+i*2,t+=.04);trackAngle(&m,t);spin(.04);
 }
 assert(hud.visible && !hud.keyWindow && !hud.mainWindow && hud.ignoresMouseEvents);
 assert(!hud.canBecomeMainWindow&&!hud.canBecomeKeyWindow);
 assert([plate isKindOfClass:NSGlassEffectView.class]&&plate.superview==hud.contentView);
 assert(hud.alphaValue>.99&&[number.stringValue isEqual:@"118°"]);
 assert([hud.screen isEqual:builtIn()] && NSContainsRect(hud.screen.visibleFrame,hud.frame));
 assert(NSContainsRect(plate.bounds,number.frame));
 printf("HUD %s %s %s clickthrough=%d focus stable=%d\n",object_getClassName(plate),
  NSStringFromRect(hud.frame).UTF8String,number.stringValue.UTF8String,hud.ignoresMouseEvents,
  before==ws.frontmostApplication.processIdentifier);
 assert(!NSApp.keyWindow&&!NSApp.active);
 if(getenv("LIDCHEST_TEST_VIEW")){
  // Render this panel's own view hierarchy only, never capture the desktop.
  NSView *v=hud.contentView;
  NSBitmapImageRep *rep=[v bitmapImageRepForCachingDisplayInRect:v.bounds];
  if(rep){
   [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
   [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@"panel.png" atomically:YES];
  }
 }
 if(!ws.accessibilityDisplayShouldReduceMotion){
  spin(.54);
  assert(hud.visible&&hud.alphaValue<1);
  update(&m,124,t+=.04);trackAngle(&m,t);
  spin(.11);assert(hud.alphaValue>.99);
 }
 for(int i=0;i<9;i++){
  update(&m,117-3*i,t+=.04);trackAngle(&m,t);spin(.04);
 }
 assert([number.stringValue isEqual:@"96°"]);
 double last=stamp()-.04;
 while(hud.visible&&stamp()-last<1.1)spin(.01);
 assert(!hud.visible&&!hold&&!fade);
 printf("Hidden after %.3f seconds, no key or main window\n",stamp()-last);
 for(int i=0;i<8;i++){update(&m,93+i,t+=.04);trackAngle(&m,t);}
 assert(hud.visible);resetHUD();assert(!hud.visible&&!hold&&!fade);
 t+=3;
 for(int i=0;i<8;i++){update(&m,126,t+=.04);trackAngle(&m,t);assert(!hud.visible);}
 for(int i=0;i<6;i++){update(&m,122,t+=.04);trackAngle(&m,t);}
 assert(hud.visible&&[number.stringValue isEqual:@"122°"]);
 for(int i=0;i<24;i++){
  int sample=122+(int[]){1,1,0,-1,-1,0}[i%6];
  update(&m,sample,t+=.04);trackAngle(&m,t);spin(.04);
 }
 assert(!hud.visible);
 for(int i=0;i<36;i++){update(&m,122-i/9,t+=.04);trackAngle(&m,t);}
 assert(hud.visible&&[number.stringValue isEqual:@"119°"]);
 update(&m,68,t+=.04);trackAngle(&m,t);
 update(&m,68,t+=.04);trackAngle(&m,t);
 assert(!hud.visible);
 puts("PASS fast and slow moves, closing, fade cancellation, immediate sleep dismissal, wake, startup, jitter at rest and after movement, spike and jump");
}

static void testCadence(void){
 const int speeds[]={5,7,10,14,20,25,30,40,45,50,55,60,65,75,90,120,160,240};
 for(int tick=0;tick<2;tick++)for(int k=0;k<sizeof(speeds)/sizeof(int);k++){
  double speed=speeds[k];
  double worst=0,lag=0,tail=0;
  for(int dir=-1;dir<=1;dir+=2){
   double origin=dir>0?8:92,target=origin,p=origin;
   Sweep s={.position=origin};
   FoldFilter ff={0};
   double sum=0,square=0,delay=0,now=0;
   int count=0;
   for(int i=1;i<=floor(80*120/speed);i++){
    double t=i/120.;
    now=t;
    double sampleTime=t+(tick?.17*sin(i*9.169)/120.:0);
    int input=(int)llround(origin+dir*speed*sampleTime);
    int val=filtered(&ff,input,sampleTime);
    if(val<0)continue;
    if(val!=target){steer(&s,val,sampleTime);target=val;}
    double x=sweepStep(&s,target,t);
    assert((x-p)*dir>=-1e-8&&(target-x)*dir>=-1e-8);
    if(t>fmin(.18+6/speed,24/speed)){
     double v=dir*(x-p)*120;
     sum+=v;square+=v*v;delay+=(t-dir*(x-origin)/speed);count++;
    }
    p=x;
   }
   assert(count);
   double mean=sum/count;
   worst=fmax(worst,sqrt(fmax(0,square/count-mean*mean))/mean);
   lag=fmax(lag,delay/count);
   for(int i=1;i<=50&&p!=target;i++){
    double x=sweepStep(&s,target,now+i/120.);
    assert((x-p)*dir>=-1e-8&&(target-x)*dir>=-1e-8);
    tail=fmax(tail,i/120.);p=x;
   }
   assert(p==target&&!s.velocity);
  }
  printf("ramp %3d jitter %d variation %.2f%% lag %.1fms settle <=%.1fms\n",speeds[k],tick,100*worst,1000*lag,1000*tail);
 }
}
static void testTracking(void){
 for(int hz=60;hz<=120;hz+=60){
  double dt=1./hz;
  Sweep s={50,0,0,0};steer(&s,51,0);
  int steps=0;double p=50,t90=0;
  for(int i=1;i<=hz;i++){
   double a=sweepStep(&s,51,i*dt);
   assert(a>=p&&a<=51);if(a>50&&a<51)steps++;
   if(a>=50.9&&!t90)t90=i*dt;
   p=a;
  }
  assert(p==51&&s.velocity==0&&steps>=7);
  double sum=0;int samples=0;double target=0;
  FoldFilter sample={0};
  s=(Sweep){28,0,0,0};
  for(int i=1;i<=hz/2;i++){
   double t=i*dt;
   double ideal=28+120*t;
   double v=filtered(&sample,(int)llround(ideal),t);
   if(v<0)continue;
   if(v!=target){steer(&s,v,t);target=v;}
   double angle=sweepStep(&s,v,t);
   assert(angle<=v);
   if(t>.10){sum+=(ideal-angle)/120;samples++;}
  }
  double mean=sum/samples;
  assert(mean<.046);
  printf("Timing model %d Hz: %d fractional positions per isolated degree, t90 %.1f ms; at 120 deg/sec mean lag %.2f ms with median\n",hz,steps,1000*t90,1000*mean);
  p=s.position;
  steer(&s,p-1,.5);assert(sweepStep(&s,p-1,.5+dt)<p);
  assert(sweepStep(&s,93,1.1)==93&&!s.velocity);
 }
}
static void benchmarkLayer(void){
 if(!glassAllowed()||!readyToReveal())return;
 bench=YES;firstTile=lastTile=firstTick=lastTick=0;
 presented=frameCount=slowGaps=0;
 printf("Built-in display maximum=%ld, link preference=%ld\n",(long)builtIn().maximumFramesPerSecond,(long)preferredHz(builtIn()));
 [reveal follow:72];spin(.05);
 // Synthetic image, no ScreenCaptureKit input. The same fullscreen Metal layer
 // receives an integer triangle wave and presents its interpolated positions.
 const int W=(int)renderer.surface.drawableSize.width,H=(int)renderer.surface.drawableSize.height;
 CVPixelBufferRef streamFrame=NULL;
 NSDictionary *attrs=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{},(id)kCVPixelBufferMetalCompatibilityKey:@YES};
 assert(W>0&&H>0&&CVPixelBufferCreate(NULL,W,H,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)attrs,&streamFrame)==0);
 CVPixelBufferLockBaseAddress(streamFrame,0);
 for(int y=0;y<H;y++){
  uint8_t *row=(uint8_t *)CVPixelBufferGetBaseAddress(streamFrame)+y*CVPixelBufferGetBytesPerRow(streamFrame);
  for(int x=0;x<W;x++){
   row[4*x]=90+70*(H-y)/H;row[4*x+1]=60+90*x/W;row[4*x+2]=58+42*y/H;row[4*x+3]=255;
  }
 }
 CVPixelBufferUnlockBaseAddress(streamFrame,0);
 assert([renderer ingest:streamFrame]);spin(.08);
 NSUInteger updates=renderer.updates;
 firstTile=lastTile=firstTick=lastTick=0;presented=frameCount=slowGaps=0;clockStarts=0;linkNominal=0;
 double start=stamp();
 NSTimer *input=[NSTimer timerWithTimeInterval:1./120. repeats:YES block:^(NSTimer *timer){
   double u=fmod(stamp()-start,.80);
   int a=(int)lround(72-60*(u<.40?u:.80-u));
   double ti=stamp();assert([renderer ingest:streamFrame]);ingestCost+=stamp()-ti;[reveal follow:a];
 }];
 input.tolerance=.00025;
 [NSRunLoop.mainRunLoop addTimer:input forMode:NSRunLoopCommonModes];
 spin(1.65);[input invalidate];
 CVPixelBufferRelease(streamFrame);
 printf("Synthetic input %dx%d %.1f updates/s\n",W,H,(renderer.updates-updates)/(stamp()-start));
 [reveal follow:100];spin(.13);bench=NO;
 printf("Full-display synthetic test: %d callbacks (%.1f Hz), %d Metal presentations (%.1f/s), %d gaps above 12.7 ms\n",frameCount,(frameCount-1)/MAX(.001,lastTick-firstTick),presented,MAX(0,presented-1)/MAX(.001,lastTile-firstTile),slowGaps);
 printf("Display link active %.2fs, nominal %.2f/s, restarts %d, low power %d, thermal %ld, mirrored %d\n",linkLast-linkFirst,frameCount/linkNominal,clockStarts,NSProcessInfo.processInfo.lowPowerModeEnabled,(long)NSProcessInfo.processInfo.thermalState,CGDisplayIsInMirrorSet([builtIn().deviceDescription[@"NSScreenNumber"] unsignedIntValue]));
 printf("CPU avg frame %.2fms max %.2fms guard %.2fms present %.2fms ingest %.2fms\n",tickCost*1e3/ticksTimed,1e3*peakTick,guardCost*1e3/ticksTimed,presentCost*1e3/ticksTimed,ingestCost*1e3/nbIngest);
 printf("Benchmark GPU average ingest %.2fms draw %.2fms\n",gpuIngest/MAX(1,nbIngest),gpuDraw/MAX(1,nbDraw));
 assert(!requests&&!reveal.window&&!renderer.tex&&frameCount>30);
}

static void testProjection(void){
 testTracking();
 testing=YES;wantsPerspective=YES;accessOK=NO;
 assert(!mayRead());accessOK=YES;assert(!mayRead()&&!requests);
 renderer=[RayRenderer new];assert(renderer);
 const int w=640,h=400;
 CVPixelBufferRef buffer=NULL;
 NSDictionary *attrs=@{(id)kCVPixelBufferIOSurfacePropertiesKey:@{},(id)kCVPixelBufferMetalCompatibilityKey:@YES};
 assert(CVPixelBufferCreate(NULL,w,h,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)attrs,&buffer)==0);
 CVPixelBufferLockBaseAddress(buffer,0);
 uint8_t *base=CVPixelBufferGetBaseAddress(buffer);
 for(int j=0;j<h;j++)for(int i=0;i<w;i++){
  uint8_t *v=base+j*CVPixelBufferGetBytesPerRow(buffer)+4*i;
  v[0]=255;v[1]=lround(255.*(h-1-j)/(h-1));v[2]=lround(255.*i/(w-1));v[3]=255;
 }
 CVPixelBufferUnlockBaseAddress(buffer,0);
 assert([renderer ingest:buffer]);
 CVPixelBufferRelease(buffer);
 MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:NO];
 desc.usage=MTLTextureUsageRenderTarget;desc.storageMode=MTLStorageModeShared;
 id<MTLTexture> output=[renderer.device newTextureWithDescriptor:desc];assert(output);
 uint8_t *bytes=malloc(w*h*4);
 int angles[]={100,95,90,75,60,45,30,20,15,0};
 for(int a=0;a<10;a++){
  int deg=angles[a];
  assert([renderer paint:output angle:deg drawable:nil]);
  [output getBytes:bytes bytesPerRow:w*4 fromRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0];
  const uint8_t *tip=bytes+w*2,*hinge=bytes+(h-1)*w*4+w*2,*point=bytes+4*((h*3/4)*w+w*2/3);
  assert(hinge[0]>198&&hinge[1]<3&&abs(hinge[2]*2-hinge[0])<4);
  if(deg<16)assert(tip[0]<=3);
  if(deg>=25){
   double d=2.5,y=.25,s=sin((100-deg)*M_PI/180),c=cos((100-deg)*M_PI/180);
   double u=.5+d*(2./3.-.5)/(d-y*s),v=y*(d*c-.5*s)/(d-y*s);
   assert(fabs((double)point[1]/point[0]-v)<.018);
   assert(fabs((double)point[2]/point[0]-u)<.018);
  }
  printf("GPU %d degrees: top %d/255 hinge %d/255 sample=(%.3f,%.3f)\n",deg,tip[0],hinge[0],(double)point[2]/point[0],(double)point[1]/point[0]);
 }
 free(bytes);
 if(glassAllowed()&&readyToReveal()){
  reveal=[LidReveal new];lens=[LiveLens new];
  [reveal follow:55];spin(.05);assert(reveal.window.ignoresMouseEvents);
  [lens request];assert(!requests&&!lens.pending&&!lens.stream);
  showFine(550);assert(drawPixels());spin(.12);
  assert(hudProjected&&fabs(hudTilt-55)<.001&&!CATransform3DIsIdentity(carrier.layer.sublayerTransform));
  assert(renderer.surface.superlayer==reveal.face.layer&&reveal.face.shading.hidden);
  [reveal follow:76];spin(.16);
  assert(drawPixels()&&reveal.face.angle==76);spin(.06);
  assert(hudProjected&&fabs(hudTilt-76)<.001&&[number.stringValue isEqual:@"55.0°"]);
  puts("PASS live Metal draw updates indicator transform, measured label independent");resetHUD();
  benchmarkLayer();
  [reveal follow:100];spin(.08);
  assert(!reveal.window&&!renderer.tex&&!renderer.surface&&!lens.stream&&!hudProjected);
  puts("PASS synthetic CVPixelBuffer presented via click-through CAMetalLayer, release at 100");
 }
 [renderer purge];assert(!renderer.tex&&!renderer.surface&&requests==0);
 puts("PASS generated input, native Metal, predicted source positions, 100 identity, dark edge and teardown; no desktop stream");
}

static void testCycle(void){
 double prev=1;
 for(int a=0;a<=100;a++){
  Optics outer=optics(a,1),mid=optics(a,.5),inner=optics(a,0);
  assert(outer.fog<=prev+1e-6&&mid.fog<=outer.fog&&inner.fog==0);
  assert(outer.shade>=mid.shade&&mid.shade>=inner.shade);
  assert(outer.shade<=1.0&&outer.shade>=0);
  if(a%15==0||a==100)printf("%d degrees: frost %.3f/%.3f/%.3f from hinge to edge, edge dim %.3f\n",a,inner.fog,mid.fog,outer.fog,outer.shade);
  prev=outer.fog;
 }
 assert(prev==0&&optics(100,.5).shade==0&&optics(131,1).fog==0);
 NSBitmapImageRep *img=[NSBitmapImageRep imageRepWithData:focusMask(42).TIFFRepresentation];
 assert(img.hasAlpha&&[img colorAtX:3 y:4].alphaComponent>.85&&[img colorAtX:3 y:507].alphaComponent<.01);
 FoldFilter t={0};double now=0;
 for(int i=0;i<5;i++)filtered(&t,110,now+=.04);
 assert(filtered(&t,35,now+=.04)==110&&filtered(&t,110,now+=.04)==110);
 for(int i=0;i<5;i++)filtered(&t,59,now+=.04);
 for(int i=0;i<36;i++)assert(filtered(&t,(int[]){58,59,60,59}[i%4],now+=.04)==59);
 for(int i=59;i<=103;i++)filtered(&t,i,now+=.04);
 assert(t.previous>=100);
 assert(filtered(&t,20,now+=.5)<0);
 puts("PASS 0-100 monotone optics and gradient orientation, jitter, spike and stale samples");
}
static double fastSweepModel(double speed,double reportHz){
 double worst=0;
 for(int phase=0;phase<8;phase++){
  Sweep s={10,0,0,0};double start=phase/8./reportHz,next=start;
  double target=10,mean=0,previous=10;int count=0;
  for(int i=1;i<=120;i++){
   double now=i/120.;
   double real=10+fmax(0,now-start)*speed;if(real>=99)break;
   while(next<=now+.0000001){
    double p=round((10+(next-start)*speed)*10)/10;
    if(p!=target){steer(&s,p,next);target=p;}
    next+=1/reportHz;
   }
   double x=sweepStep(&s,target,now);
   assert(x<=target+1e-8&&x>=previous-1e-8&&x<100);previous=x;
   if(real>30){mean+=(real-x)/speed;count++;}
  }
  assert(count);worst=fmax(worst,mean/count);
 }
 return worst;
}
static void fastRates(void){
 int speeds[]={90,150,240};
 for(int h=0;h<2;h++)for(int k=0;k<3;k++){
  double rate=h?120:13.5;
  printf("Opening %.1f reports/s at %d deg/s: worst phase mean tracking lag %.2fms\n",rate,speeds[k],1e3*fastSweepModel(speeds[k],rate));
 }
}
static void testBadge(void){
 pid_t front=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
 showFine(765);spin(.10);
 assert(hud.visible&&!hud.keyWindow&&!hud.mainWindow&&hud.ignoresMouseEvents);
 assert(plate.superview==carrier&&!carrier.isFlipped);
 double h=hudHeight,y=hudCenter;
 double peak=0;double base=NSMidY(plate.frame);
 for(int a=100;a>=0;a--){
  tiltBadge(a,YES);
  CATransform3D t=carrier.layer.sublayerTransform;
  if(a==100)assert(CATransform3DIsIdentity(t));
  CGPoint anchor=carrier.layer.anchorPoint;
  double py=anchor.y*carrier.frame.size.height;
  double px=anchor.x*carrier.frame.size.width;
  for(int j=-1;j<=1;j++)for(int k=-1;k<=1;k++){
   double x=NSMidX(plate.frame)+78*k-px, local=base+27*j-py;
   double w=t.m14*x+t.m24*local+t.m44;
   assert(w>.4);
   double X=(t.m11*x+t.m21*local+t.m41)/w+px;
   double Y=(t.m12*x+t.m22*local+t.m42)/w+py;
   assert(X>3&&Y>3&&X<carrier.frame.size.width-3&&Y<carrier.frame.size.height-3);
   if(a>=64){
    double p=(100-a)*M_PI/180.,s=sin(p),D=eyeDistance;
    double v=(y+Y-base)/h;
    double u=(X-NSMidX(plate.frame))*D/(D-v*s);
    double back=h*v*(D*cos(p)-.5*s)/(D-v*s);
    assert(fabs(back-y-27*j)<.001&&fabs(u-78*k)<.001);
   }
   if(!j&&!k)peak=fmax(peak,Y-base);
  }
  assert([number.stringValue isEqual:@"76.5°"]);
 }
 assert(peak>12);
 tiltBadge(100,NO);
 assert(CATransform3DIsIdentity(carrier.layer.sublayerTransform));
 assert(!hudProjected);resetHUD();
 printf("PASS badge projected 101 angles, inverse matches Metal from 64-100, shallow-angle travel %.1fpt, no clipping, stable number, focus stable %d\n",peak,front==NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier);
}
static void testFastOpen(void){
 fastRates();
 assert(fastSweepModel(150,13.5)<.043);
 assert(fastSweepModel(150,120)<.014);
 Sweep s={50,0,0,0};
 steer(&s,64,.01);double x=sweepStep(&s,64,.01+1./120.);
 assert(x>=62&&x<=64);
 steer(&s,58,.019);assert(!s.quick&&sweepStep(&s,58,.03)<x);
 assert(sweepStep(&s,45,1.2)==45&&!s.quick);
 puts("PASS no extrapolation beyond measurement, reversal cancels fast path and wake resets");
 if(glassAllowed()&&readyToReveal())testBadge();
}
static void testDirect(void){
 double t=5; Fine q={0};RevealTravel m={0};
 int noise[]={8701,8702,8694,8697,8698,8701,8699,8691,8697,8705,8696,8700,8690,8709};
 for(int i=0;i<140;i++){
  int x=noise[i%14];t+=.074;int quiet=precise(&q,x,t);
  assert(effectTenths(&m,x,quiet,t)==870&&!m.moving);
 }
 int direct=0,changed=0,total=0;
 int steps[]={8680,8650,8620,8590,8580,8570,8560,8550,8560,8570,8580,8590,8600,8610,8620,8630,8640,8650,8660,8670,8680,8690,8700,8710};
 for(int i=0;i<sizeof(steps)/sizeof(int);i++){
  int raw=steps[i];t+=.074;
  int quiet=precise(&q,raw,t);
  int result=effectTenths(&m,raw,quiet,t);
  if(i>=3){
   total++;
   if(quiet!=raw/10)changed++;
   if(result==raw/10)direct++;
   assert(m.moving&&result==raw/10);
  }
  for(int j=1;j<=7;j++)assert(effectTenths(&m,raw,quiet,t+j*.008)==result);
 }
 assert(changed>0);
 printf("PASS moving targets direct %d/%d incl. one-tenth reversal, %d formerly delayed by HUD filter\n",direct,total,changed);
 for(int i=0;i<40;i++){
  int raw=10+noise[i%14];t+=.074;int quiet=precise(&q,raw,t);
  int value=effectTenths(&m,raw,quiet,t);
  if(i>=7)assert(!m.moving&&value==871);
 }
 assert(effectTenths(&m,-1,-1,t+.01)==-1&&!m.count);
 assert(effectTenths(&m,10010,1001,t+=.45)==1001&&!m.moving);
 assert(effectTenths(&m,9910,991,t+=.08)==991&&m.moving);
 assert(effectTenths(&m,9900,991,t+=.07)==990);
 assert(effectTenths(&m,10000,991,t+=.07)==1000&&m.clear);
 assert(effectTenths(&m,9990,1000,t+=.07)==999&&!m.clear);
 assert(effectTenths(&m,9000,900,t+=.51)==900&&!m.moving);
 assert(effectTenths(&m,8020,802,t+=.01)==802&&m.moving);
 printf("PASS independent rest filter, 1-degree entry, clear at 100, immediate 99.9 closing, gap reset and missing input\n");
}

static void testFine(void){
 testDirect();
 Fine q={0};double t=1;
 int rest[]={10701,10702,10694,10697,10698,10701,10699,10691,10697,10705,10696,10700,10690,10709};
 for(int k=0;k<8;k++)for(int j=0;j<14;j++){
  int x=precise(&q,rest[j],t+=.074);
  assert(x==1070);
 }
 assert(q.ready&&q.updates==0);
 for(int i=1;i<=16;i++){
  int v=10700+i*10;
  for(int j=0;j<6;j++)precise(&q,v+(int[]){2,-1,0,1,-1,2}[j],t+=.074);
  assert(q.shown==1070+i);
 }
 for(int i=15;i>=0;i--){
  int v=10700+i*10;
  for(int j=0;j<6;j++)precise(&q,v+(int[]){-2,1,0,-1,1,-2}[j],t+=.074);
  assert(q.shown==1070+i);
 }
 assert(precise(&q,-1,t+=.1)==-1&&!q.ready);
 assert(precise(&q,9951,t+=.4)==995&&!q.ready);
 // 13 Hz fractional transitions must produce in-between frames and
 // stop at the latest observed tenth. Use the same display tracker.
 for(int dir=-1;dir<=1;dir+=2){
  Sweep path={.position=51};double p=51,target=51;int fractional=0;
  for(int i=1;i<=240;i++){
   double now=i/120.;
   if(i%9==1&&i<=180){target+=dir*.1;steer(&path,target,now);}
   double x=sweepStep(&path,target,now);
   assert((x-p)*dir>=-1e-8&&(target-x)*dir>=-1e-8);
   if(x!=p&&fabs(x*10-round(x*10))>.005)fractional++;
   p=x;
  }
  assert(p==target&&fractional>=110);
  printf("PASS 20 measured-tenth targets, direction %d, %d intermediate frames, stopped without overshoot\n",dir,fractional);
 }
 puts("PASS rest trace 106.90-107.09, 32 consecutive tenths in both directions, invalid report fallback and wake reseed");
}
static void testFineDisplay(void){
 if(!glassAllowed()||!readyToReveal())return;
 Fine q={0};double t=1;
 for(int k=0;k<12;k++){
  int before=q.shown;
  precise(&q,9350+(k%2?2:-2),t+=.075);fineHUD(&q,t,before);
 }
 assert(!hud.visible);
 for(int k=0;k<7;k++){
  int before=q.shown;
  precise(&q,9360+(k%2?1:-1),t+=.075);fineHUD(&q,t,before);
 }
 spin(.095);
 assert(hud.visible&&!hud.keyWindow&&hud.ignoresMouseEvents);
 assert([number.stringValue isEqual:@"93.6°"]&&NSContainsRect(plate.bounds,number.frame));
 showFine(1318);assert([number.stringValue isEqual:@"131.8°"]&&NSContainsRect(plate.bounds,number.frame));
 spin(.84);assert(!hud.visible);
 reveal=[LidReveal new];
 [reveal follow:93.5];[reveal follow:93.6];spin(.25);
 assert(fabs(reveal.face.angle-93.6)<.001);
 [reveal follow:93.7];spin(.28);assert(fabs(reveal.face.angle-93.7)<.001);
 [reveal follow:100];assert(!reveal.window&&!reveal.clock);
 resetOpening();
 double u=stamp();
 for(int i=0;i<5;i++){
  int x=9210;u+=.07;
  int quiet=precise(&fine,x,u);tryMeasured(92,u,effectTenths(&travel,x,quiet,u));
 }
 assert(reveal.window&&fabs(reveal.target-92.1)<.001);
 int degrees[]={9367,9376,9386,9396,9406,9396,9386,9376,9386,9990,10000};
 for(int i=0;i<sizeof(degrees)/sizeof(int);i++){
  int x=degrees[i];u+=.073;
  int quiet=precise(&fine,x,u);int aim=effectTenths(&travel,x,quiet,u);
  tryMeasured((x+50)/100,u,aim);
  if(x==10000)assert(!reveal.window);
  else assert(reveal.window&&fabs(reveal.target-.1*((x+5)/10))<.001);
  spin(.025);
 }
 resetOpening();
 puts("PASS effect entry point, moving targets incl. immediate fractional reversals, clear at 100.0");

 puts("PASS silent rest, first tenth HUD 93.6, 131.8 fits, fades, fractional live renderer, clear at 100");
}

static void testClamshell(void){
 assert(!reveal.window);
 clamshellEvent(NULL,powerRoot,kIOPMMessageClamshellStateChange,(void*)(uintptr_t)kClamshellStateBit);
 assert(shut&&!reveal.window);
 clamshellEvent(NULL,powerRoot,kIOPMMessageClamshellStateChange,NULL);
 assert(!shut);
 double t=stamp();
 suspended=YES;for(int i=0;i<5;i++)tryOpening(40,t+=.04);
 assert(!reveal.window);suspended=NO;
 sessionAway=YES;for(int i=0;i<5;i++)tryOpening(50,t+=.04);
 assert(!reveal.window);sessionAway=NO;
 for(int i=0;i<5;i++)tryOpening(106,t+=.04);
 assert(!reveal.window);
 if(!glassAllowed()||!readyToReveal()){puts("No accessible display to test live renderer");return;}
 int track[]={104,99,89,76,64,52,52,52,52};
 for(int i=0;i<9;i++){tryOpening(track[i],stamp());spin(.042);}
 spin(.17);
 assert(reveal.window.visible&&reveal.window.ignoresMouseEvents&&reveal.face.angle==52);
 NSInteger frames=reveal.frames;
 for(int i=0;i<19;i++){tryOpening(52,stamp());spin(.04);}
 assert(!reveal.clock&&frames==reveal.frames&&reveal.face.angle==52);
 for(int i=0;i<5;i++){tryOpening(72,stamp());spin(.042);}spin(.15);assert(reveal.face.angle==72);
 for(int i=0;i<5;i++){tryOpening(52,stamp());spin(.042);}spin(.15);assert(reveal.face.angle==52);
 for(int i=0;i<4;i++){tryOpening(100,stamp());spin(.041);}
 assert(!reveal.window&&!reveal.clock&&!reveal.safety);
 puts("PASS real renderer with synthetic 104→52, stable for 760 ms, 72→52 reversal, no window at 100, suspended and session guards");
}

static void clickSwitch(int i){
 BOOL old=choices[i];
 assert(button[i].enabled);
 [button[i] performClick:nil];spin(.12);
 assert(choices[i]!=old && button[i].state==choices[i]);
}
static void portrait(NSString *name){
 NSView *view=desk.contentView;
 [view layoutSubtreeIfNeeded];[view displayIfNeeded];
 NSBitmapImageRep *rep=[view bitmapImageRepForCachingDisplayInRect:view.bounds];
 if(rep){
  [view cacheDisplayInRect:view.bounds toBitmapImageRep:rep];
  [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:name atomically:YES];
 }
}

static void trialPreset(int i){
 preset.selectedSegment=i;
 assert([preset sendAction:preset.action to:preset.target]);
 assert(guitar==(i==1));
}

static void testTravel(void){
 Motion m={0};double t=2;
 int a[]={103,103,103,104,103,132,103,103,105,108,112,117,121,126,130,131,131,131,130,132,131,125,121,121,125,131,131,125,119,114,109,105,105,105,110,116,122,128,131,131,131};
 int hits=0;
 for(int i=0;i<sizeof(a)/sizeof(int);i++){
  Event e=update(&m,a[i],t+=.04);
  renderMotion(e,stamp());
  if(i<=8)assert(!slide&&!chord.playing);
  if(i==11)assert(stroke.direction==1&&stroke.fast);
  assert(e.crack==(i==16||i==39));
  if(e.crack){
   assert(!slide&&chord.playing&&!snap.playing);
   hits++;[chord stop];
  }
  if(i==29)assert(stroke.direction==-1&&!m.armed);
  if(i==32)assert(m.armed&&m.prev==105);
  spin(.04);
 }
 assert(hits==2);
 for(int i=0;i<10;i++)renderMotion(update(&m,88,(t+=i?.04:2.)),stamp());
 assert(!slide&&!chord.playing);
 puts("PASS simulated Fret Slide through actual motion renderer, two chords at 131 after rearming at exactly 105, startup, spike, wake");
}
static void testGuitar(void){
 assert(strings.length==8*8640*2);
 assert(chord.duration>.38&&chord.duration<.5);
 for(int i=0;i<8;i++){
  NSData *wave=takeWav(i);
  const int16_t *p=(const int16_t *)((const char *)wave.bytes+44);
  int n=(int)(wave.length-44)/2,peak=0;
  for(int j=0;j<n;j++)peak=MAX(peak,abs(p[j]));
  assert(p[0]==0&&p[n-1]==0&&peak>1500&&peak<=5100);
 }
 for(int dir=-1;dir<=1;dir+=2){
  Stroke g={0};
  int slow=selectTake(&g,dir,.12,1);
  assert(slow/2==(dir<0));
  for(int i=1;i<20;i++)assert(selectTake(&g,dir,.12,1+i*.08)<0);
  int quick=selectTake(&g,dir,.82,2.6);
  assert(quick/2==2+(dir<0));
  for(int i=1;i<20;i++)assert(selectTake(&g,dir,.82,2.6+i*.08)<0);
  assert(quick!=selectTake(&g,dir,.7,5.));
  assert(selectTake(&g,-dir,.7,5.08)/2==2+(dir>0));
 }
 guitar=YES;stopSlide();
 double start=stamp();
 assert(creak((Event){1,.12}));
 AVAudioPlayer *soft=slide;
 assert(fabs(soft.duration-.12)<.002);
 printf("Gesture first play call took %.2f ms\n",1000*(stamp()-start));
 spin(.04);decaySlide(stamp());spin(.04);decaySlide(stamp());
 spin(.04);decaySlide(stamp());spin(.075);
 assert(!slide&&!soft.playing);stopSlide();
 for(int dir=1;dir>=-1;dir-=2){
  assert(creak((Event){dir,.75}));AVAudioPlayer *active=slide;
  assert(active.playing&&fabs(active.duration-.36)<.002);
  for(int j=0;j<3;j++){spin(.07);assert(creak((Event){dir,.7}));assert(active==slide);}
  spin(.12);decaySlide(stamp());spin(.07);assert(!slide&&!active.playing);
 }
 stopSlide();assert(creak((Event){1,.8}));
 AVAudioPlayer *early=slide;spin(.12);decaySlide(stamp());spin(.07);assert(!slide&&!early.playing);stopSlide();
 assert(creak((Event){0,0}));assert(!slide);spin(.2);
 assert(playSnap()&&chord.playing&&!snap.playing);
 spin(.78);assert(!chord.playing);
 assert(!slide);
 testTravel();
 guitar=NO;
 puts("PASS 8 recorded takes, slow and quick direction pairs, no reattack, stop fade, independent resize and 131-degree chord routing");
}

static void checkPreview(void){
 printf("Preview allowed=%d desktop=%d protected=%d frontPolicy=%ld\n",glassAllowed(),readyToReveal(),NSApp.protectedDataAvailable,(long)NSWorkspace.sharedWorkspace.frontmostApplication.activationPolicy);
 NSView *hit=[desk.contentView hitTest:NSMakePoint(NSMidX(preview.frame),NSMidY(preview.frame))];
 assert(hit==preview||[hit isDescendantOf:preview]);
 if(!glassAllowed()){assert(!preview.enabled);puts("Preview suppressed by system accessibility preference");return;}
 if(!readyToReveal()){puts("Desktop unavailable for preview");return;}
 pid_t old=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
 [preview performClick:nil];
 assert(reveal.window&&reveal.window.visible&&reveal.window.ignoresMouseEvents);
 assert(!reveal.window.keyWindow&&!reveal.window.mainWindow&&!reveal.window.canBecomeVisibleWithoutLogin);
 assert(NSEqualRects(reveal.window.frame,builtIn().frame));
 assert(reveal.face.glass.blendingMode==NSVisualEffectBlendingModeBehindWindow&&reveal.face.glass.maskImage);
 spin(.62);
 assert(reveal.face.angle<50&&reveal.face.angle>=0);
 printf("Midfold height=%.1f of %.1f alpha=%.2f frames=%ld visible=%d\n",reveal.face.glass.frame.size.height,reveal.face.bounds.size.height,reveal.window.alphaValue,(long)reveal.frames,reveal.seen);
 spin(1.83);
 assert(!reveal.window&&!reveal.clock&&!reveal.safety&&!reveal.face);
 assert(reveal.seen&&reveal.frames>4&&reveal.elapsed<2.32);
 printf("PASS local Preview button, focus stable=%d, click-through, on built-in screen, removed\n",old==NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier);
}
static void testControls(BOOL verifyOnly){
 testing=YES;trustedNow=NO;
 settings=[NSURL fileURLWithPath:[NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:@"test-controls.plist"]];
 loadPreferences();
 if(verifyOnly){
  assert(!guitar&&!choices[Fold]);
  assert(!choices[All]&&!choices[Creak]&&choices[Snap]&&!choices[Angle]&&choices[Resize]);
  assert(!enabled(Snap)&&!canWatch(YES));
  for(int i=0;i<Total;i++)choices[i]=YES;
  guitar=YES;assert(savePreferences(nil));loadPreferences();assert(guitar);
  for(int i=0;i<Total;i++)assert(enabled(i));
  puts("PASS fresh process restored mixed choices and master; restored all defaults in test domain");
  return;
 }
 for(int i=0;i<Total;i++)assert(enabled(i));
 pid_t front=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
 [controls present];spin(.36);
 assert(desk.visible&&!desk.keyWindow&&!desk.mainWindow&&desk.level<NSNormalWindowLevel);
 assert(NSContainsRect((builtIn()?:NSScreen.mainScreen).visibleFrame,desk.frame));
 assert(!desk.ignoresMouseEvents&&!hud.visible);
 assert([resizeDetail.stringValue containsString:@"Accessibility"]);
 assert(guitar&&preset.selectedSegment==1);
 assert(!wantsPerspective&&perspective.enabled&&!requests);
 [perspective performClick:nil];spin(.13);assert(wantsPerspective&&!accessOK&&!requests);
 loadPreferences();assert(wantsPerspective);
 [perspective performClick:nil];spin(.13);assert(!wantsPerspective&&!requests);
 puts("PASS explicit opt-in switch and persistence, dormant without access");
 portrait(@"controls.png");
 checkPreview();
 assert(creak((Event){1,.14})&&slide.playing);
 trialPreset(0);assert(!slide&&!chord.playing&&!guitar);spin(.15);portrait(@"wood.png");
 assert(creak((Event){-1,.28}));assert(!slide);
 trialPreset(1);assert(guitar&&!snap.playing);
 loadPreferences();assert(guitar);
 for(int i=0;i<Total;i++){
  NSRect frame=button[i].frame;
  assert(frame.size.width>20&&frame.size.height>10);
  NSView *hit=[desk.contentView hitTest:NSMakePoint(NSMidX(frame),NSMidY(frame))];
  assert(hit==button[i]||[hit isDescendantOf:button[i]]);
  if(i==Angle){showAngle(110);assert(hud.visible);}
  clickSwitch(i);
  for(int j=1;j<Total;j++) assert(enabled(j)==(i!=All&&i!=j));
  if(i==Creak)assert(!creak((Event){1,.3}));
  if(i==Snap)assert(!playSnap());
  if(i==Angle)assert(!hud.visible&&!hold&&!fade);
  if(i==Resize)assert(!canWatch(YES)&&!creak((Event){0,0}));
  clickSwitch(i);
 }
 assert(!canWatch(NO)&&canWatch(YES));
 trustedNow=YES;refreshControls();assert([resizeDetail.stringValue isEqual:@"When resizing ends"]);trustedNow=NO;refreshControls();
 clickSwitch(Creak);clickSwitch(Angle);clickSwitch(Fold);clickSwitch(All);assert(!preview.enabled);
 assert(!playSnap()&&!creak((Event){-1,.2})&&!creak((Event){0,0})&&!canWatch(YES));
 for(int i=1;i<Total;i++)assert(!button[i].enabled);
 trialPreset(0);assert(!enabled(Creak)&&!choices[Angle]&&!choices[All]);
 spin(.18);portrait(@"paused.png");
 clickSwitch(All);
 assert(!enabled(Creak)&&enabled(Snap)&&!enabled(Angle)&&enabled(Resize));
 clickSwitch(All);
 [cross performClick:nil];spin(.08);assert(!desk.visible);
 [controls applicationShouldHandleReopen:NSApp hasVisibleWindows:NO];
 spin(.1);assert(desk.visible&&!choices[All]&&!button[Snap].enabled);
 assert(!desk.keyWindow && !desk.mainWindow);
 printf("PASS five individual switches, master, no AX prompt, close/reopen, nonactivating=%d\n",front==NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier);
 [desk orderOut:nil];
}


static int calls;
static Boolean mockAX(CFDictionaryRef options){
 assert(CFDictionaryGetCount(options)==1);
 assert(CFDictionaryGetValue(options,kAXTrustedCheckOptionPrompt)==kCFBooleanTrue);
 calls++;
 return false;
}
static void testOnboarding(void){
 assert(!askForWindowSounds(NULL,mockAX));
 assert(!askForWindowSounds("--test",mockAX));
 assert(!askForWindowSounds("--enable-window-sounds-extra",mockAX));
 assert(!calls);
 assert(askForWindowSounds("--enable-window-sounds",mockAX)&&calls==1);
 assert(!canWatch(NO)&&canWatch(YES));
 suspended=YES;assert(!canWatch(YES));suspended=NO;
 printf("PASS simulated AX request once, default silent, consent gate off/on, suspended off, pid %d\n",getpid());
}
