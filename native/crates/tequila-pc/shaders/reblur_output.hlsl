// Apply bounded corrections to nonzero opaque reflections only.
// dxc -T cs_6_0 -E main -HV 2021 -Fo reblur_output.dxil reblur_output.hlsl
// RGB9E5 packing shared with raw_energy.hlsl, see its credits.
uint pack_title_rgb9e5(float3 color) {
    color = float3(color.r > 0.0 ? min(color.r, 65408.0) : 0.0,
                   color.g > 0.0 ? min(color.g, 65408.0) : 0.0,
                   color.b > 0.0 ? min(color.b, 65408.0) : 0.0);
    float peak = max(asfloat(0x37800000u), max(color.r, max(color.g, color.b)));
    uint bias_bits = (asuint(peak) + 0x07804000u) & 0x7f800000u;
    precise float3 mantissa = color + asfloat(bias_bits);
    uint3 m = asuint(mantissa) & 511u;
    uint exponent = (bias_bits << 4u) + 0x10000000u;
    return m.r | (m.g << 9u) | (m.b << 18u) | exponent;
}

cbuffer Frame : register(b0) { uint2 dims; uint two; uint indirect; }
Texture2D<float4> filtered : register(t0);
Texture2D<float> viewZ : register(t1);
ByteAddressBuffer dispatch : register(t2);
RWTexture2D<uint> first : register(u0);
RWTexture2D<uint> second : register(u1);
uint blendWord(uint w, float3 color) {
    float3 c = float3(w&511,(w>>9)&511,(w>>18)&511)*exp2(float(w>>27)-24.0);
    float k = max(c.r,max(c.g,c.b))*.25;
    return pack_title_rgb9e5(max(0,c+clamp((color-c)*.65,-k,k)));
}
[numthreads(8,8,1)]
void main(uint2 p : SV_DispatchThreadID) {
    if (any(p>=dims) || (indirect && any(dispatch.Load3(0)==0))) return;
    if (viewZ[p]>=10000) return;
    float3 v=filtered[p].rgb;
    if (!all(isfinite(v)) || v.x<=0) return;
    float3 c=max(0,float3(v.x-v.z+v.y,v.x+v.z,v.x-v.z-v.y));
    uint w=first[p];
    if (w==0) return;
    first[p]=blendWord(w,c);
    // Never overwrite distinct history data with this frame's filtered result.
    if (two && second[p]==w) second[p]=blendWord(w,c);
}
