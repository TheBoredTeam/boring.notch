#include <metal_stdlib>
using namespace metal;

[[ stitchable ]]
half4 liquidGlassLip(
    float2 position,
    half4 inputColor,
    float width,
    float height,
    float highlightStrength,
    float dispersion,
    float lipThickness
) {
    float2 size = max(float2(width, height), float2(1.0));
    float2 uv = position / size;
    float x = saturate(uv.x);
    float fromBottom = 1.0 - saturate(uv.y);
    float thickness = clamp(lipThickness, 0.04, 0.6);

    // Keep all shader light in the lower lip. The actual backdrop refraction
    // comes from SwiftUI's clear glass behind this transparent overlay.
    float lipMask = 1.0 - smoothstep(thickness * 0.78, thickness, fromBottom);
    float cornerLeft = exp(-pow(x / 0.16, 2.0));
    float cornerRight = exp(-pow((1.0 - x) / 0.16, 2.0));
    float cornerWeight = saturate(cornerLeft + cornerRight);
    float unevenSweep = 0.5 + 0.5 * sin(x * 17.0 + sin(x * 8.0) * 1.7);

    float specCenter = thickness * (0.16 + 0.035 * sin(x * 9.0 + 0.7));
    float specWidth = max(thickness * 0.018, 0.0015);
    float specular = exp(-pow((fromBottom - specCenter) / specWidth, 2.0));
    float cornerGlints = exp(-pow((fromBottom - thickness * 0.28) / (thickness * 0.07), 2.0))
        * cornerWeight;
    float highlight = saturate(highlightStrength)
        * lipMask
        * (0.54 * specular * (0.35 + 0.65 * unevenSweep) + 0.78 * cornerGlints);

    float dispersionAmount = saturate(dispersion);
    float fringeWidth = max(thickness * 0.045, 0.002);
    float violet = exp(-pow((fromBottom - thickness * 0.31) / fringeWidth, 2.0));
    float blue = exp(-pow((fromBottom - thickness * 0.39) / fringeWidth, 2.0));
    float pink = exp(-pow((fromBottom - thickness * 0.47) / fringeWidth, 2.0));
    float chromaMask = dispersionAmount * lipMask * (0.3 + 0.7 * cornerWeight);

    float shadow = 0.11 * lipMask
        * exp(-pow((fromBottom - thickness * 0.67) / (thickness * 0.15), 2.0));

    float3 color = float3(0.0);
    color += float3(0.42, 0.16, 0.72) * violet * chromaMask * 0.38;
    color += float3(0.12, 0.46, 0.96) * blue * chromaMask * 0.34;
    color += float3(0.96, 0.30, 0.58) * pink * chromaMask * 0.30;
    color += float3(1.0) * highlight;
    color = max(color, float3(0.0));

    float alpha = saturate(max(max(violet, blue), pink) * chromaMask * 0.42 + highlight + shadow);
    color = mix(color, float3(0.0), shadow * (1.0 - highlight));
    return half4(half3(color), half(alpha));
}
