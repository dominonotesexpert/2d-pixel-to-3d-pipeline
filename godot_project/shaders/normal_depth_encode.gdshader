shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

// Encodes opaque object silhouette mask + view-space normal + linear depth for razor-sharp 1px contour & crease lines!
// IMPORTANT: Never write to ALPHA in fragment() — in Godot 4 that moves the mesh to the transparent pass and disables depth writes!
// An opaque shader on a transparent_bg SubViewport automatically writes alpha=1.0 WITH full hardware Z-buffer depth sorting!
varying vec3 v_view_nrm;
varying float v_lin_depth;

void vertex() {
    v_view_nrm = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
    vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
    v_lin_depth = clamp((-vp.z - 4.0) / 18.0, 0.0, 1.0);
}

void fragment() {
    vec3 n = normalize(v_view_nrm);
    ALBEDO = vec3(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, v_lin_depth);
}
