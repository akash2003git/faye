// Prosecco opaque reflections -> NRD 4.18 REBLUR, normal layout 2, linear roughness.
// Wave D2.3: real ray hit-distance (traced + 8-neighbor hole fill + signed rr_hit fallback)
// and depth-gated bounded Toksvig normal-variance roughness for night wet-road anti-sparkle.
// dxc -nologo -T cs_6_0 -E main -HV 2021 -O3 -Qstrip_reflect -Fo reblur_input.dxil reblur_input.hlsl
cbuffer Frame : register(b0) {
    uint2 dims;
    uint two;
    uint indirect;
    float p22;
    float p32;
    uint2 hitSize;
    // bit 0: Toksvig normal-variance roughness; bit 1: traced hits+owners; bit 2: signed rr_hit fallback
    uint flags;
}
Texture2D<uint> words : register(t0);
Texture2D<float4> surface : register(t1);
Texture2D<float> depth : register(t2);
Texture2D<float> hits : register(t3);
Texture2D<uint> owners : register(t4);
ByteAddressBuffer dispatch : register(t5);
RWTexture2D<float4> signal : register(u0);
RWTexture2D<float4> guide : register(u1);
RWTexture2D<float> viewZ : register(u2);
RWTexture2D<float4> motion : register(u3);

float3 decode_oct_unit(float3 rgb) {
    uint3 b = uint3(saturate(rgb) * 255.0 + 0.5);
    uint pk = b.r | (b.g << 8) | (b.b << 16);
    float2 o = float2(pk & 4095u, pk >> 12) * (2.0 / 4095.0) - 1.0;
    float z = 1.0 - dot(abs(o), float2(1.0, 1.0));
    o -= sign(o) * max(0.0, -z);
    float3 v = float3(o, z);
    float len2 = dot(v, v);
    return len2 > 1e-12 ? v * rsqrt(len2) : float3(0.0, 0.0, 1.0);
}

// Bounded depth-gated screen-space Toksvig normal variance: flat surfaces stay untouched,
// bumpy grazing wet roads get effective filtered roughness so REBLUR suppresses night sparkle.
float reblur_toksvig_roughness(uint2 p, float3 n, float d, float r) {
    static const int2 offsets[4] = { int2(-1, 0), int2(1, 0), int2(0, -1), int2(0, 1) };
    float eps = max(d * 0.04, 0.08);
    float variance = 0.0;
    float count = 0.0;
    [unroll] for (uint i = 0; i < 4; ++i) {
        int2 tap = int2(p) + offsets[i];
        if (any(tap < 0) || any(tap >= int2(dims))) {
            continue;
        }
        float tz = depth[tap];
        if (!(tz > 0.0)) {
            continue;
        }
        float td = abs(p32 / (tz + p22));
        if (!isfinite(td) || abs(td - d) > eps) {
            continue;
        }
        float4 tm = surface[tap];
        if (!all(isfinite(tm)) || !any(tm.rgb) || any(tm < 0.0) || any(tm > 1.0)) {
            continue;
        }
        float alignment = dot(n, decode_oct_unit(tm.rgb));
        if (alignment > 0.6) {
            variance += max(1.0 - alignment, 0.0);
            count += 1.0;
        }
    }
    return (count > 0.0 && variance > 0.0)
        ? min(sqrt(r * r + min(0.5 * variance / count, 0.09)), 1.0)
        : r;
}

bool owner_traced(uint owner) {
    return owner != 0xffffffffu && (owner & 0xa0000000u) == 0x80000000u;
}

[numthreads(8, 8, 1)]
void main(uint2 p : SV_DispatchThreadID) {
    if (any(p >= dims)) return;
    motion[p] = 0;  // World space. Camera motion is supplied by the two matrix pairs.
    float z = depth[p];
    float4 m = surface[p];
    float d = abs(p32 / (z + p22));
    if ((indirect && any(dispatch.Load3(0) == 0)) || !all(isfinite(m)) ||
        !isfinite(d) || d < .001 || d >= 10000 || z <= 0 || any(m < 0) || any(m > 1)) {
        guide[p] = float4(.5, .5, 1, 0); signal[p] = 0; viewZ[p] = 65504; return;
    }
    viewZ[p] = d;
    uint3 bytes = uint3(m.rgb * 255 + .5);
    uint packed = bytes.r | (bytes.g << 8) | (bytes.b << 16);
    float2 oct = float2(packed & 4095, packed >> 12) * (2.0 / 4095.0) - 1;
    float nz = 1 - dot(abs(oct), float2(1, 1));
    oct -= sign(oct) * max(0, -nz);
    float3 n_raw = float3(oct, nz);
    float len2 = dot(n_raw, n_raw);
    float3 n = len2 > 1e-12 ? n_raw * rsqrt(len2) : float3(0.0, 0.0, 1.0);
    float r = max(.003, m.a);
    float r_guide = r;
    [branch] if ((flags & 1u) != 0u && r < 0.99) {
        r_guide = max(.003, reblur_toksvig_roughness(p, n, d, r));
    }
    guide[p] = float4(.5 + .5 * (oct.y + oct.x), .5 + .5 * (oct.y - oct.x), .5 + (nz < 0 ? -.5 : .5) * r_guide, 0);
    uint w = words[p];
    float3 c = float3(w & 511, (w >> 9) & 511, (w >> 18) & 511) * exp2(float(w >> 27) - 24.0);
    float hit = 1.0;
    if (all(hitSize > 0)) {
        uint2 at = min(p * hitSize / dims, hitSize - 1);
        // Normalize hit distance using the SAME Toksvig-adjusted `r_guide` sent in `guide[p]` so NRD's
        // `REBLUR_FrontEnd_GetNormHitDist` filter width matches 1:1 on bumpy wet roads (no 1.79x mismatch).
        float range = (3.0 + d * 0.1) * lerp(20.0, 1.0, (1.0 - exp2(-200.0 * r_guide * r_guide)) * sqrt(r_guide));
        if ((flags & 4u) != 0u) {
            // Signed-meter rr_hit fallback: negative values encode valid SSR hits (match guides.hlsl `abs(raw)`).
            float t = hits[at];
            float dist = abs(t);
            if (isfinite(t) && dist > 0.001 && dist < 65504.0) {
                hit = clamp(dist / range, .0001, 1.0);
            }
        } else {
            // Traced ray hit-distance + owner bitmask, with depth+normal-gated 8-neighbor hole fill for sparse/half-res grids.
            uint owner = owners[at];
            bool traced = owner_traced(owner);
            float t = traced ? hits[at] : 0.0;
            if (traced && isfinite(t) && t < 0.0) {
                hit = 1.0;
            } else if (isfinite(t) && t > 0.0) {
                hit = clamp(t / range, .0001, 1.0);
            } else if ((flags & 2u) != 0u) {
                static const int2 nbrs[8] = {
                    int2(-1, 0), int2(1, 0), int2(0, -1), int2(0, 1),
                    int2(-1, -1), int2(1, -1), int2(-1, 1), int2(1, 1)
                };
                float eps = max(d * 0.04, 0.08);
                int2 full_max = int2(dims) - 1;
                float inv_sum = 0.0;
                float w_sum = 0.0;
                uint sky_votes = 0u;
                uint hit_votes = 0u;
                [unroll] for (uint i = 0; i < 8; ++i) {
                    int2 sp = int2(at) + nbrs[i];
                    if (any(sp < 0) || any(sp >= int2(hitSize))) {
                        continue;
                    }
                    if (!owner_traced(owners[sp])) {
                        continue;
                    }
                    float nt = hits[sp];
                    if (!isfinite(nt)) {
                        continue;
                    }
                    // Depth + normal discontinuity guard so foreground/background silhouette edges never smear hit distance.
                    int2 dp = clamp(int2(((2u * uint2(sp) + 1u) * dims - 1u) / (2u * hitSize)), int2(0, 0), full_max);
                    float nz_tap = depth[dp];
                    if (!(nz_tap > 0.0)) {
                        continue;
                    }
                    float nd = abs(p32 / (nz_tap + p22));
                    if (!isfinite(nd) || abs(nd - d) > eps) {
                        continue;
                    }
                    float4 nm = surface[dp];
                    if (!all(isfinite(nm)) || !any(nm.rgb) || any(nm < 0.0) || any(nm > 1.0)) {
                        continue;
                    }
                    if (dot(n, decode_oct_unit(nm.rgb)) <= 0.85) {
                        continue;
                    }
                    if (nt < 0.0) {
                        sky_votes += 1u;
                    } else if (nt > 0.0) {
                        float wt = i < 4 ? 2.0 : 1.0;
                        inv_sum += wt / max(nt, 0.05);
                        w_sum += wt;
                        hit_votes += 1u;
                    }
                }
                if (hit_votes > 0u && hit_votes >= sky_votes) {
                    hit = clamp((w_sum / inv_sum) / range, .0001, 1.0);
                }
            }
        }
    }
    float mid = (c.r + c.b) * .5;
    signal[p] = float4(.5 * (mid + c.g), .5 * (c.r - c.b), .5 * (c.g - mid), hit);
}
