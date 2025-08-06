#include <metal_stdlib>
using namespace metal;

// MARK: - Blend Intensity Kernel Ultra-Veloce

/// Kernel Metal per blend intensity CORRETTO (no luminosità alterata)
kernel void blendIntensityKernel(texture2d<float, access::read> originalTexture [[ texture(0) ]],
                                texture2d<float, access::read> filteredTexture [[ texture(1) ]],
                                texture2d<float, access::write> outputTexture [[ texture(2) ]],
                                constant float &intensity [[ buffer(0) ]],
                                uint2 gid [[ thread_position_in_grid ]]) {
    
    // Bounds check
    if (gid.x >= outputTexture.get_width() || gid.y >= outputTexture.get_height()) {
        return;
    }
    
    // Leggi pixel
    float4 originalPixel = originalTexture.read(gid);
    float4 filteredPixel = filteredTexture.read(gid);
    
    // CORREZIONE: Per intensità molto basse, ritorna quasi originale
    if (intensity < 0.05) {
        outputTexture.write(originalPixel, gid);
        return;
    }
    
    // Per intensità molto alte, ritorna quasi filtrato
    if (intensity > 0.95) {
        outputTexture.write(filteredPixel, gid);
        return;
    }
    
    // NUOVO: Blend matematicamente corretto che preserva luminosità
    // Formula: result = original + (filtered - original) * intensity
    float4 difference = filteredPixel - originalPixel;
    float4 blendedPixel = originalPixel + (difference * intensity);
    
    // Mantieni alpha originale
    blendedPixel.a = originalPixel.a;
    
    // Clamp per evitare valori fuori range [0, 1]
    blendedPixel = clamp(blendedPixel, 0.0, 1.0);
    
    // Scrivi risultato
    outputTexture.write(blendedPixel, gid);
}

// MARK: - Film Grain Kernel Ottimizzato

/// Kernel Metal per applicazione grana ottimizzata
kernel void filmGrainKernel(texture2d<float, access::read> inputTexture [[ texture(0) ]],
                           texture2d<float, access::read> grainTexture [[ texture(1) ]],
                           texture2d<float, access::write> outputTexture [[ texture(2) ]],
                           constant float &grainIntensity [[ buffer(0) ]],
                           uint2 gid [[ thread_position_in_grid ]]) {
    
    if (gid.x >= outputTexture.get_width() || gid.y >= outputTexture.get_height()) {
        return;
    }
    
    float4 originalPixel = inputTexture.read(gid);
    
    // Campiona grana con tiling
    uint2 grainCoord = uint2(gid.x % grainTexture.get_width(), 
                            gid.y % grainTexture.get_height());
    float4 grainPixel = grainTexture.read(grainCoord);
    
    // Applica grana con blend ottimizzato
    float grainValue = (grainPixel.r + grainPixel.g + grainPixel.b) / 3.0;
    float grainEffect = (grainValue - 0.5) * grainIntensity;
    
    float4 grainedPixel = originalPixel + float4(grainEffect, grainEffect, grainEffect, 0.0);
    grainedPixel = clamp(grainedPixel, 0.0, 1.0);
    
    outputTexture.write(grainedPixel, gid);
}

// MARK: - Multi-Step Filter Kernel

/// Kernel che applica filtro + intensità + grana in una singola passata
kernel void combinedProcessingKernel(texture2d<float, access::read> originalTexture [[ texture(0) ]],
                                    texture2d<float, access::read> lutTexture [[ texture(1) ]],
                                    texture2d<float, access::read> grainTexture [[ texture(2) ]],
                                    texture2d<float, access::write> outputTexture [[ texture(3) ]],
                                    constant float &filterIntensity [[ buffer(0) ]],
                                    constant float &grainIntensity [[ buffer(1) ]],
                                    uint2 gid [[ thread_position_in_grid ]]) {
    
    if (gid.x >= outputTexture.get_width() || gid.y >= outputTexture.get_height()) {
        return;
    }
    
    float4 originalPixel = originalTexture.read(gid);
    
    // Step 1: Applica LUT (semplificato)
    // In un'implementazione reale, qui faresti il lookup 3D LUT
    float4 filteredPixel = originalPixel; // Placeholder
    
    // Step 2: Blend intensity
    float4 intensityBlended = mix(originalPixel, filteredPixel, filterIntensity);
    
    // Step 3: Applica grana
    if (grainIntensity > 0.0) {
        uint2 grainCoord = uint2(gid.x % grainTexture.get_width(), 
                                gid.y % grainTexture.get_height());
        float4 grainPixel = grainTexture.read(grainCoord);
        float grainValue = (grainPixel.r + grainPixel.g + grainPixel.b) / 3.0;
        float grainEffect = (grainValue - 0.5) * grainIntensity;
        intensityBlended += float4(grainEffect, grainEffect, grainEffect, 0.0);
    }
    
    outputTexture.write(clamp(intensityBlended, 0.0, 1.0), gid);
}
