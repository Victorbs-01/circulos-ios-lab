// Synthetic sample: disc mask. mask[y * width + x] = 255 inside the circle of `radius`
// (pixels) centred on the grid, 0 outside. Dispatch one thread per pixel.
#include <metal_stdlib>
using namespace metal;

kernel void disc_mask(constant float &radius [[buffer(0)]],
                      device uchar *mask [[buffer(1)]],
                      uint2 gid [[thread_position_in_grid]],
                      uint2 size [[threads_per_grid]])
{
    float2 d = float2(gid) + 0.5f - float2(size) * 0.5f;
    mask[gid.y * size.x + gid.x] = dot(d, d) <= radius * radius ? 255 : 0;
}
