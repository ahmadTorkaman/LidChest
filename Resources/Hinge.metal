#include <metal_stdlib>
using namespace metal;
vertex float4 cover(uint i [[vertex_id]]) {
    return float4(i == 1 ? 3.0f : -1.0f, i == 2 ? 3.0f : -1.0f, 0, 1);
}
// Ray from a centered eye through each physical pixel to the plane at 100 degrees.
// Coordinates are normalized and measured upward from the actual hinge.
fragment float4 fold(float4 p [[position]], texture2d<float> image [[texture(0)]],
                     constant float4 &settings [[buffer(0)]]) {
    float2 xy=p.xy/settings.xy;
    float y=1-xy.y;
    float a=clamp(settings.z,0.f,100.f);
    float pitch=(100-max(a,23.5f))*0.01745329252f;
    float D=settings.w;
    float s=sin(pitch),c=cos(pitch);
    float denom=max(D-y*s,.01f);
    float2 uv=float2(.5f+D*(xy.x-.5f)/denom,1-y*max(0.f,D*c-.5f*s)/denom);
    float close=(100-a)/100;
    float fade=smoothstep(21.5f,35.f,a);
    float tilt=sin(close*1.57079633f);
    float darkTop=.997f*(1-pow(a/100,2.95f));
    float darkBottom=.19f*close*close;
    float depth=smoothstep(.02f,.75f+.19f*a/100,y);
    float shade=mix(darkBottom,darkTop,depth);
    float concealed=(1-fade)*smoothstep(0.f,.42f,y);
    float gain=(1-shade)*(1-.965f*concealed);
    // A soft clamp to extended borders and variable filter width toward the free edge.
    float2 spill=max(max(-uv,uv-1),0.f);
    float spillRadius=length(spill)*smoothstep(0.f,.15f,close);
    float radius=settings.y*(.061f*tilt*tilt*y*y*y+.09f*spillRadius);
    float lod=log2(max(1.f,1.f+radius*1.15f));
    constexpr sampler samp(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    float2 d=float2(radius/settings.x,radius/settings.y)*.45f;
    float3 col=image.sample(samp,uv,level(lod)).rgb*.36f;
    col+=(image.sample(samp,uv+float2(.92f,.38f)*d,level(lod)).rgb+
          image.sample(samp,uv-float2(.92f,.38f)*d,level(lod)).rgb+
          image.sample(samp,uv+float2(-.38f,.92f)*d,level(lod)).rgb+
          image.sample(samp,uv-float2(-.38f,.92f)*d,level(lod)).rgb)*.16f;
    float vignette=1-smoothstep(0.f,.24f,length(spill))*.62f;
    float ray=clamp(1-abs(y-.26f-.6f*tilt)*4.f,0.f,1.f);
    float light=.017f*sin(close*3.14159265f)*ray*ray;
    return float4((col*vignette+float3(.88f,.94f,1.f)*light)*gain,1);
}
