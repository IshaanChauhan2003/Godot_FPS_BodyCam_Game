shader_type canvas_item;

render_mode unshaded;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

// ---- VIGNETTE SETTINGS ----
uniform float strength : hint_range(0.0, 2.0) = 1.2;
uniform float radius : hint_range(0.0, 1.0) = 0.9;
uniform float softness : hint_range(0.0, 1.0) = 0.25;

// ---- EFFECT SETTINGS ----
uniform float base_noise : hint_range(0.0, 0.1) = 0.015;
uniform float glitch_noise : hint_range(0.0, 0.2) = 0.06;
uniform float rgb_shift : hint_range(0.0, 0.02) = 0.006;
uniform float glitch_intensity : hint_range(0.0, 0.1) = 0.02;

void fragment() {
    vec2 uv = SCREEN_UV;

    // -------------------------
    // GLITCH TRIGGER (random)
    // -------------------------
    float glitch_trigger = step(0.96, fract(sin(TIME * 6.0) * 100.0));

    // -------------------------
    // APPLY GLITCH SHIFT
    // -------------------------
    uv.x += glitch_trigger * glitch_intensity;

    vec3 color;

    // -------------------------
    // CONDITIONAL RGB SPLIT
    // -------------------------
    if (glitch_trigger > 0.0) {
        float r = texture(SCREEN_TEXTURE, uv + vec2(rgb_shift, 0.0)).r;
        float g = texture(SCREEN_TEXTURE, uv).g;
        float b = texture(SCREEN_TEXTURE, uv - vec2(rgb_shift, 0.0)).b;
        color = vec3(r, g, b);
    } else {
        color = texture(SCREEN_TEXTURE, uv).rgb;
    }

    // -------------------------
    // NOISE (always + stronger on glitch)
    // -------------------------
    float noise = fract(sin(dot(uv * (TIME + 1.0), vec2(12.9898,78.233))) * 43758.5453);
    noise = (noise - 0.5);

    float final_noise = mix(base_noise, glitch_noise, glitch_trigger);
    color += noise * final_noise;

    // -------------------------
    // VIGNETTE
    // -------------------------
    float dist = distance(uv, vec2(0.5, 0.5));
    float vignette = smoothstep(radius - softness, radius, dist);

    color *= (1.0 - vignette * strength);

    // -------------------------
    // FINAL OUTPUT
    // -------------------------
    COLOR = vec4(color, 1.0);
}