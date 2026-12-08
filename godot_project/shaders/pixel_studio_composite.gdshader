shader_type canvas_item;
render_mode unshaded;

// Universal 60 FPS Studio Pixelizer Composite (480x270 -> 4x 1080p exact square pixels!)
//   - Raw 3D mode: passes full-res smooth 3D buffer onto clean studio backdrop (dramatic Before vs After!)
//   - Pixelized mode: snaps to exact 480x270 integer pixel grid with subpixel_shift_uv camera compensation
//   - Binary 1px dark-indigo outer contour strictly on background edge + clean stepped inner crease lines
//   - Cool isometric studio turntable glow ring, crisp contact shadow & drifting arcade dust motes!

uniform sampler2D color_tex : filter_nearest;
uniform sampler2D raw_full_tex : filter_linear;
uniform sampler2D norm_depth_tex : filter_nearest;

uniform vec2 native_res = vec2(480.0, 270.0);
uniform vec2 subpixel_shift_uv = vec2(0.0, 0.0);
uniform float time_sec = 0.0;
uniform bool raw_smooth_mode = false;
uniform bool enable_pixel_grid = true;
uniform bool enable_outlines = true;
uniform vec2 stage_center_uv = vec2(0.5, 0.72);
uniform float ring_radius_px = 76.0;
uniform vec3 accent_col : source_color = vec3(0.24, 0.84, 1.0);
uniform bool trio_mode = false;

float hash21(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

vec3 render_studio_bg(vec2 px, vec2 res, float t, out vec3 glow_out) {
    vec2 uv = (px + 0.5) / res;
    glow_out = vec3(0.0);

    // Rich stepped studio backdrop (midnight slate -> deep indigo floor)
    float gy = floor(uv.y * 26.0) / 26.0;
    vec3 top_c = vec3(0.055, 0.068, 0.118);
    vec3 mid_c = vec3(0.082, 0.098, 0.165);
    vec3 flr_c = vec3(0.048, 0.056, 0.098);
    vec3 bg = mix(top_c, mid_c, smoothstep(0.0, 0.56, gy));

    // Isometric studio horizon & subtle pixel grid floor below y=0.56
    if (uv.y > 0.54) {
        float fy = (uv.y - 0.54) / 0.46;
        bg = mix(vec3(0.068, 0.082, 0.140), flr_c, floor(fy * 10.0) / 10.0);
        // Subtle isometric diamond floor grid lines
        vec2 gp = vec2(px.x - res.x * 0.5, (px.y - res.y * 0.54) * 2.0);
        float d1 = abs(mod(gp.x + gp.y + 16.0, 32.0) - 16.0);
        float d2 = abs(mod(gp.x - gp.y + 16.0, 32.0) - 16.0);
        if (d1 < 0.75 || d2 < 0.75) {
            bg += vec3(0.032, 0.045, 0.078) * (1.0 - fy * 0.6);
        }
    }

    // Glowing isometric turntable pedestal(s) + soft ground contact shadow!
    int n_rings = trio_mode ? 3 : 1;
    for (int ri = 0; ri < 3; ri++) {
        if (ri >= n_rings) break;
        vec2 c_uv = trio_mode
            ? ((ri == 0) ? vec2(0.22, 0.72) : ((ri == 1) ? vec2(0.50, 0.75) : vec2(0.78, 0.72)))
            : stage_center_uv;
        float rad = trio_mode ? 58.0 : ring_radius_px;
        vec2 c_px = c_uv * res;
        vec2 d = vec2(px.x - c_px.x, (px.y - c_px.y) * 2.25);
        float dist = length(d);

        // Soft studio contact shadow directly under the spinning 3D object
        if (dist < rad * 0.76) {
            float sh = 1.0 - smoothstep(rad * 0.25, rad * 0.76, dist);
            bg = mix(bg, vec3(0.020, 0.024, 0.048), floor(sh * 4.0) / 4.0 * 0.75);
        }

        // Outer crisp pixel turntable neon ring with subtle rotating energy ticks!
        float ring_d = abs(dist - rad);
        float ang = atan(d.y, d.x) - t * 0.9;
        float tick = step(0.15, sin(ang * 8.0));
        if (ring_d < 1.35) {
            bg = mix(bg, accent_col, 0.55 + 0.35 * tick);
        } else if (abs(dist - (rad - 6.0)) < 0.85) {
            bg = mix(bg, accent_col * 0.55, 0.45);
        }
        // Soft additive turntable floor halo
        if (ring_d < 18.0) {
            float g = pow(1.0 - ring_d / 18.0, 2.2);
            glow_out += accent_col * g * 0.16;
        }
    }

    // Subtle rising pixel dust sparks in background studio atmosphere
    for (int i = 0; i < 16; i++) {
        float fi = float(i);
        float sx = mod(hash21(vec2(fi, 3.1)) * res.x + sin(t * 0.8 + fi) * 6.0, res.x);
        float sy = mod(hash21(vec2(fi, 9.7)) * res.y - t * (8.0 + mod(fi, 4.0) * 3.0), res.y);
        vec2 dp = floor(vec2(sx, sy)) - floor(px);
        if (abs(dp.x) < 0.5 && abs(dp.y) < 0.5) {
            bg = mix(bg, mix(accent_col, vec3(1.0), 0.45), 0.42);
        }
    }

    return bg;
}

void fragment() {
    vec2 shifted_uv = UV + subpixel_shift_uv;
    vec3 bg_glow = vec3(0.0);

    if (raw_smooth_mode) {
        // Full-resolution smooth 3D showcase (for the "Raw AI 3D Mesh" Before comparison!)
        vec2 bg_px = floor(UV * native_res);
        vec3 bg = render_studio_bg(bg_px, native_res, time_sec, bg_glow);
        vec4 raw_c = texture(raw_full_tex, UV);
        vec3 col = mix(bg + bg_glow, raw_c.rgb, raw_c.a);
        COLOR = vec4(min(vec3(1.0), col), 1.0);
    } else {
        vec2 res = enable_pixel_grid ? native_res : vec2(1920.0, 1080.0);
        vec2 px_coord = floor(shifted_uv * res);
        vec2 px_uv = (px_coord + 0.5) / res;
        vec2 texel = 1.0 / native_res;

        vec3 bg = render_studio_bg(floor(shifted_uv * native_res), native_res, time_sec, bg_glow);
        vec4 col = enable_pixel_grid ? texture(color_tex, px_uv) : texture(raw_full_tex, UV);
        vec4 nd_c = texture(norm_depth_tex, px_uv);
        float is_obj = step(0.5, nd_c.a);

        vec3 out_rgb = bg + bg_glow;
        if (is_obj > 0.5) {
            out_rgb = col.rgb;
            // Clean depth-discontinuity interior contour ONLY where one body part overlaps another (zero noisy normal confetti!)
            if (enable_outlines && enable_pixel_grid) {
                vec4 nd_r = texture(norm_depth_tex, px_uv + vec2(texel.x, 0.0));
                vec4 nd_d = texture(norm_depth_tex, px_uv + vec2(0.0, texel.y));
                float d_diff = max(
                    (nd_r.a > 0.5) ? (nd_r.b - nd_c.b) : 0.0,
                    (nd_d.a > 0.5) ? (nd_d.b - nd_c.b) : 0.0
                );
                if (d_diff > 0.052) {
                    out_rgb = mix(out_rgb * 0.35, vec3(0.04, 0.05, 0.12), 0.55);
                }
            }
        } else if (enable_outlines && enable_pixel_grid) {
            float adj = max(
                max(step(0.5, texture(norm_depth_tex, px_uv + vec2(-texel.x, 0.0)).a),
                    step(0.5, texture(norm_depth_tex, px_uv + vec2( texel.x, 0.0)).a)),
                max(step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0, -texel.y)).a),
                    step(0.5, texture(norm_depth_tex, px_uv + vec2(0.0,  texel.y)).a))
            );
            if (adj > 0.5) {
                out_rgb = vec3(0.035, 0.042, 0.095);
            }
        }

        COLOR = vec4(min(vec3(1.0), out_rgb), 1.0);
    }
}
