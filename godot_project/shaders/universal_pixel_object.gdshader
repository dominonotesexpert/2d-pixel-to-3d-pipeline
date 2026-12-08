shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// Universal 3D-to-Pixel Object Shader — works on ANY 3D model (Mecha, Chest, Car, Character, Prop)!
// Toggle cleanly between:
//   - Raw Tripo 3D (smooth linear mipmapped texture + smooth shading -> plastic clay look)
//   - Switch 1: Pure NEAREST quantized pixel texture (zero bilinear/mipmap blur!)
//   - Switch 2: Crisp 3-band arcade cel shading + directional rim pop + glowing emissive visor/lamp protection!

uniform sampler2D raw_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D pixel_tex : filter_nearest, repeat_enable;
uniform bool use_nearest_quant = true;
uniform bool use_cel_lighting = true;
uniform float pixel_uv_snap = 256.0;

varying vec3 v_world_nrm;
varying vec3 v_view_nrm;

void vertex() {
    v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
    v_view_nrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
    vec3 albedo;
    if (use_nearest_quant) {
        // Sample crisp 36-color quantized texture with pure NEAREST (zero blur, zero mipmap washout, zero UV tearing!)
        albedo = texture(pixel_tex, UV).rgb;
    } else {
        albedo = texture(raw_tex, UV).rgb;
    }

    vec3 n_w = normalize(v_world_nrm);
    vec3 n_v = normalize(v_view_nrm);
    vec3 key_dir = normalize(vec3(0.55, 0.72, 0.42));
    vec3 rim_dir = normalize(vec3(-0.62, 0.35, -0.70));
    float ndl = dot(n_w, key_dir);
    float rim_raw = pow(1.0 - clamp(abs(n_v.z), 0.0, 1.0), 2.2) * max(0.0, dot(n_w, rim_dir) * 0.5 + 0.5);

    // Protect bright glowing accents (cyan visors, sapphire chest runes, warm amber headlights!)
    float cyan_glow = smoothstep(0.28, 0.58, albedo.b + albedo.g * 0.65 - albedo.r * 1.45);
    float amber_glow = smoothstep(0.52, 0.84, albedo.r * 0.9 + albedo.g * 0.7 - albedo.b * 1.2) * step(0.72, max(albedo.r, albedo.g));
    float emissive = clamp(max(cyan_glow, amber_glow * 0.65), 0.0, 1.0);

    vec3 lit;
    if (!use_cel_lighting) {
        // Smooth plastic Lambert/Phong shading (typical raw AI 3D look)
        float diff = max(ndl, 0.0);
        float spec = pow(max(dot(reflect(-key_dir, n_w), vec3(0.0, 0.35, 0.93)), 0.0), 18.0) * 0.22;
        lit = albedo * (0.48 + diff * 0.62) + vec3(spec);
    } else {
        // Crisp 3-band arcade pixel-art cel shading (warm sunlit highlight / true mid / cool indigo shadow)
        float raw = clamp(ndl * 0.5 + 0.5, 0.0, 1.0);
        float band = step(0.34, raw) * 0.5 + step(0.68, raw) * 0.5;
        vec3 shade_tint = (band < 0.25)
            ? vec3(0.56, 0.60, 0.82)
            : ((band < 0.75) ? vec3(0.96, 0.96, 1.00) : vec3(1.16, 1.12, 1.03));
        // Subtle crisp stepped cyan/sky arcade rim light on grazing silhouettes
        float stepped_rim = step(0.42, rim_raw);
        lit = albedo * shade_tint + vec3(0.18, 0.36, 0.56) * stepped_rim * 0.32;
    }

    lit = mix(lit, albedo * 1.22, emissive * 0.75);
    ALBEDO = clamp(lit, vec3(0.0), vec3(1.0));
}
