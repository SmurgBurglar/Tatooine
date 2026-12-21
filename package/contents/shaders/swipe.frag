#version 440
// Uncovers `toTex` beneath `fromTex`. Each pulse moves the edge further along.
// Purely a mask: every pixel is one wallpaper, the other, or a blend at the edge.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;   // 0..1, linear in time
    float pulses;     // number of pulses, 0 = one steady film-style move
    float rest;       // below 1, share of each pulse spent holding still
    float snap;       // 1 = gentle, higher = sharper start to each pulse
    float angle;      // radians, direction of travel (0 = left to right);
                      // for the clock, where the hand starts (0 = 12 o'clock)
    float softness;   // half-width of the edge blend, share of the swipe length
    float wave;       // height of the edge's curve, share of the swipe length
    float style;      // see the list in main()
    float band;       // 0 = uncover toTex for good; otherwise uncover only a
                      // passing stretch this wide, with `cover` around it
    vec2 resolution;
    vec2 subject;     // centre of the iris, 0..1
    vec4 cover;
};

layout(binding = 1) uniform sampler2D fromTex;
layout(binding = 2) uniform sampler2D toTex;

void main()
{
    vec2 uv = qt_TexCoord0;
    vec2 dir = vec2(cos(angle), sin(angle));
    vec2 px = (uv - 0.5) * resolution;
    float span = abs(dir.x) * resolution.x + abs(dir.y) * resolution.y;
    float line = dot(px, dir) / span + 0.5;
    float across = dot(px, vec2(-dir.y, dir.x)) / span;
    vec2 aim = (subject - 0.5) * resolution;
    float radius = length(px - aim);
    float corner = length(abs(aim) + resolution * 0.5); // farthest corner

    // along: when each pixel is uncovered (0 first, 1 last).
    // unit: pixels per 1.0 of along, used to antialias the edge.
    float along = line;
    float unit = span;
    float curve = 0.0;
    int kind = int(style + 0.5);
    float turn = 1.0;
    if (kind == 9) {            // counter-clockwise clock
        kind = 2;
        turn = -1.0;
    }
    if (kind == 2) {            // clock hand
        along = fract((atan(px.x, -px.y) - angle) * turn / 6.28318531 + 2.0);
        unit = 6.28318531 * length(px);
    } else if (kind == 3) {     // iris opening
        along = radius / corner;
        unit = corner;
    } else if (kind == 4) {     // iris closing
        along = 1.0 - radius / corner;
        unit = corner;
    } else if (kind == 5) {     // barn doors opening
        along = abs(line - 0.5) * 2.0;
        unit = span * 0.5;
    } else if (kind == 6) {     // barn doors closing
        along = 1.0 - abs(line - 0.5) * 2.0;
        unit = span * 0.5;
    } else if (kind == 7) {     // blinds
        along = fract(line * 8.0);
        unit = span / 8.0;
    } else {                    // 1: straight edge
        curve = wave;
    }

    float soft = max(softness, min(0.75 / max(unit, 1.0), 0.02));
    float margin = max(softness, 0.02) + curve; // start and end fully clear

    float p = clamp(progress, 0.0, 1.0);
    float travelled = p;
    if (pulses >= 1.0) {
        float beat = min(p * pulses, pulses - 0.0001);
        float x = clamp(fract(beat) / (1.0 - rest), 0.0, 1.0);
        travelled = (floor(beat) + smoothstep(0.0, 1.0, 1.0 - pow(1.0 - x, snap))) / pulses;
    }
    float lead = mix(-margin, 1.0 + margin + band, travelled);
    float s = lead - along + curve * sin(across * 9.0);
    float reveal = smoothstep(-soft, soft, s);
    if (band > 0.0) {
        reveal -= smoothstep(-soft, soft, s - band); // covered again behind
    }

    // Clock and blinds repeat, so the line they start from is an edge as well.
    // Blur the uncovered stretch at both ends and wrap it round.
    if (kind == 2 || kind == 7) {
        float head = min(travelled * (1.0 + band), 1.0);
        float tail = band > 0.0 ? max(travelled * (1.0 + band) - band, 0.0) : 0.0;
        reveal = 0.0;
        for (int lap = -1; lap <= 1; ++lap) {
            float at = along + float(lap);
            reveal += smoothstep(-soft, soft, head - at) - smoothstep(-soft, soft, tail - at);
        }
    }
    if (kind == 8) { // fade: the whole picture at once
        reveal = travelled;
        if (band > 0.0) { // in, stay for the band's share of the time, and out
            float ramp = max((1.0 - band) * 0.5, 0.1);
            reveal = smoothstep(0.0, ramp, min(travelled, 1.0 - travelled));
        }
    }
    reveal = p >= 1.0 ? (band > 0.0 ? 0.0 : 1.0) : clamp(reveal, 0.0, 1.0);

    vec4 above = band > 0.0 ? vec4(cover.rgb, 1.0) : texture(fromTex, uv);
    fragColor = mix(above, texture(toTex, uv), reveal) * qt_Opacity;
}
