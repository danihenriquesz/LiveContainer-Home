// LiveContainer Home • 2026-12-23
#include <metal_stdlib>
using namespace metal;

// Input is a crop of the actual Home wallpaper with a 12 pt guard band.
// The optical axis stays fixed as the user drags the page control. Only
// wallpaper samples move, never the glyphs, icons or touch coordinates.
[[ stitchable ]] float2 lcHomeLens(float2 position, float2 size, float dock, float lean) {
    float2 extent = 0.5f * size;
    float2 p = position - extent - 12.0f;
    float radius = extent.y * mix(1.0f, 0.84f, dock);
    float2 q = abs(p) - extent + radius;
    float2 corner = max(q, 0.0f);
    float distance = radius - length(corner) - min(max(q.x, q.y), 0.0f);
    float2 normal = sign(p) * corner / max(length(corner), 0.001f);
    float rim = 1.0f - smoothstep(0.0f, mix(6.5f, 14.0f, dock), distance);
    float bend = rim * mix(5.2f, 9.0f, dock);
    // Flat central glass magnifies gently. The rolled edge reverses the
    // displacement and catches detail just outside the original bounds.
    float2 shift = -p * mix(0.065f, 0.028f, dock) + normal * bend;
    shift.x += lean * (1.4f + 1.6f * rim);
    return position + clamp(shift, -10.0f, 10.0f);
}
