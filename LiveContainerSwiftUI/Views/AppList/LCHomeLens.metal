// LiveContainer Home • 2026-12-23
#include <metal_stdlib>
using namespace metal;

// Input is a crop of the actual Home wallpaper with a 12 pt guard band.
// Only the bar tilt changes during scrubbing. Foreground
// glyphs, icons and touch coordinates never enter the optical pass.
[[ stitchable ]] float2 lcHomeLens(float2 position, float2 size, float dock, float lean) {
    float2 extent = 0.5f * size;
    float2 p = position - extent - 12.0f;
    float radius = extent.y * mix(1.0f, 0.84f, dock);
    float2 q = abs(p) - extent + radius;
    float2 corner = max(q, 0.0f);
    float distance = radius - length(corner) - min(max(q.x, q.y), 0.0f);
    float2 normal = sign(p) * corner / max(length(corner), 0.001f);
    // A convex edge reads *inward*. The optical path changes fastest at
    // the bevel, then relaxes into a nearly flat center. This folds contours
    // back at the rim instead of smearing them over the underlying wallpaper.
    float depth = max(distance, 0.0f) / max(extent.y, 1.0f);
    float rim = exp(-depth * (5.0f + 9.0f * depth));
    float reach = min(extent.y * mix(0.52f, 0.67f, dock), 36.0f);
    float2 shift = -normal * (reach * rim);
    shift -= p * mix(0.032f, 0.012f, dock);
    shift.x += lean * (1.1f + 1.8f * rim);
    return position + clamp(shift, -38.0f, 38.0f);
}
