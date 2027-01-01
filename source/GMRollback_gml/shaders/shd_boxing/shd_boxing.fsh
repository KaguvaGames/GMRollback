// The ring of the demo "Robot boxing", worked out for every point of the picture: no models, no pictures.
// scr_boxing_view sends where the two robots are and how they stand.
precision highp float;
varying vec2 v_uv;
uniform vec4 u_view;    // aspect, seconds, the camera's x, how far away it is
uniform vec2 u_turn;    // sine and cosine of how far the camera stands to the side
uniform vec4 u_hit;     // the last blow: x, height, age (0..1), how hard (0..1)
// each robot: _where = x, height, lean, looks to (+1 right, -1 left); _hands = the two fists, forward and height each;
// _state = steps, hurt (0..1), fallen (0..1), charged (0..1); _head = pushed back, eyes (0 fine, 1 hurt, 2 glad), squeezed, shield
uniform vec4 u_a_where;
uniform vec4 u_a_hands;
uniform vec4 u_a_state;
uniform vec4 u_a_head;
uniform vec4 u_b_where;
uniform vec4 u_b_hands;
uniform vec4 u_b_state;
uniform vec4 u_b_head;

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
mat2 turn(float a) { float c = cos(a); float s = sin(a); return mat2(c, -s, s, c); }
float box(vec3 p, vec3 b, float r) { vec3 q = abs(p) - b + r; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r; }
float rod(vec3 p, vec3 a, vec3 b, float r) { vec3 q = p - a; vec3 d = b - a; return length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0)) - r; }
float disc(float across, float along, float r, float h) { vec2 d = vec2(across - r, abs(along) - h); return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)); }
float soft(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }

vec2 best;
void add(float d, float m) { if (d < best.x) best = vec2(d, m); }

// materials: 1 canvas, 2 rope, 3 post, 4 dark metal, 5 light metal, 6 visor, 7 white; + 10 the first robot's, + 20 the second's:
// 1 body, 2 glove, 3 eyes, 4 light on the chest, 5 stripe
void robot(vec3 p, vec4 w, vec4 hands, vec4 st, vec4 hd, float id) {
    vec3 q = vec3((p.x - w.x) * w.w, p.y - w.y, p.z);
    float near = length(q - vec3(0.0, 0.95, 0.0)) - 1.75;
    if (near > 0.3) { best.x = min(best.x, near); return; }
    // falls on its back
    q.x -= 0.10 * st.z;
    q.y -= 0.32 * st.z;
    q.xy = turn(1.52 * st.z) * q.xy;
    q.xz = turn(0.62) * q.xz;
    float s = sin(st.x * 6.2832);
    float c = cos(st.x * 6.2832);
    float air = smoothstep(0.02, 0.3, w.y) * (1.0 - st.z);
    // legs, with wide feet
    vec3 f1 = vec3(0.20 + 0.20 * s - 0.12 * air, 0.11 + 0.10 * max(c, 0.0) * abs(sign(s)) + 0.10 * air, 0.25);
    vec3 f2 = vec3(-0.18 - 0.20 * s - 0.20 * air, 0.11 + 0.10 * max(-c, 0.0) * abs(sign(s)) + 0.16 * air, -0.25);
    float low = 0.10 * hd.z;
    add(rod(q, vec3(0.0, 0.64 - low, 0.17), f1, 0.085), 4.0);
    add(rod(q, vec3(0.0, 0.64 - low, -0.17), f2, 0.085), 4.0);
    add(box(q - f1 - vec3(0.06, -0.01, 0.0), vec3(0.24, 0.10, 0.145), 0.07), id + 1.0);
    add(box(q - f2 - vec3(0.06, -0.01, 0.0), vec3(0.24, 0.10, 0.145), 0.07), id + 1.0);
    // everything above the hips leans
    vec3 b = q - vec3(0.0, 0.62 - low, 0.0);
    b.xy = turn(w.z) * b.xy;
    add(box(b - vec3(0.0, 0.04, 0.0), vec3(0.19, 0.10, 0.25), 0.05), 4.0);
    vec3 t = b - vec3(0.0, 0.45, 0.0);
    float body = box(t, vec3(0.27 + 0.06 * t.y, 0.33, 0.37 + 0.16 * t.y), 0.15);
    add(body * 0.92, id + 1.0);
    add(max(abs(body) - 0.012, abs(t.y + 0.14) - 0.028), id + 5.0);
    float round_light = length(t.yz - vec2(0.05, 0.0));
    add(max(abs(round_light - 0.135) - 0.028, abs(t.x - 0.28) - 0.035), 5.0);
    add(max(round_light - 0.112, abs(t.x - 0.28) - 0.022), id + 4.0);
    // the head on its neck
    add(disc(length(b.xz), b.y - 0.84, 0.10, 0.08), 4.0);
    vec3 h = b - vec3(0.0, 0.88, 0.0);
    h.xy = turn(-hd.x) * h.xy;
    h -= vec3(0.03, 0.21, 0.0);
    add(box(h, vec3(0.24, 0.205, 0.275), 0.10), id + 1.0);
    add(box(h - vec3(0.205, 0.005, 0.0), vec3(0.055, 0.115, 0.215), 0.045), 6.0);
    vec3 e = vec3(h.x - 0.258, h.y - 0.012, abs(h.z) - 0.10);
    float eye;
    if (hd.y < 0.5) eye = box(e, vec3(0.012, 0.058, 0.036), 0.012);
    else if (hd.y < 1.5) { vec2 k = turn(0.785) * e.yz; eye = max(min(max(abs(k.x) - 0.014, abs(k.y) - 0.062), max(abs(k.y) - 0.014, abs(k.x) - 0.062)), abs(e.x) - 0.012); }
    else eye = max(max(abs(length(e.yz + vec2(0.035, 0.0)) - 0.055) - 0.014, -e.y - 0.03), abs(e.x) - 0.012);
    add(eye, id + 3.0);
    add(disc(length(h.xy), abs(h.z) - 0.30, 0.10, 0.045), 5.0);
    add(box(h - vec3(-0.02, 0.215, 0.0), vec3(0.19, 0.035, 0.055), 0.025), id + 5.0);
    // the arms: shoulder, elbow, glove
    for (int i = 0; i < 2; i++) {
        float side = i == 0 ? 1.0 : -1.0;
        vec2 fist = i == 0 ? hands.xy : hands.zw;
        vec3 sh = vec3(0.0, 0.66, 0.47 * side);
        vec3 g = vec3(fist.x, fist.y - 0.62, mix(0.36, 0.02, smoothstep(0.45, 1.15, fist.x)) * side);
        vec3 d = g - sh;
        float l = length(d);
        float bend = sqrt(max(0.40 - 0.25 * l * l, 0.0)) * 0.75;
        vec3 el = sh + d * 0.5 + normalize(vec3(-0.35, -0.9, 0.55 * side)) * bend;
        add(length(b - sh) - 0.165, id + 5.0);
        add(rod(b, sh, el, 0.075), 4.0);
        add(length(b - el) - 0.10, 5.0);
        add(rod(b, el, g - normalize(g - el) * 0.10, 0.082), 4.0);
        vec3 a = normalize(g - el);
        vec3 k = b - g;
        float along = dot(k, a);
        add(disc(length(k - a * along), along + 0.185, 0.135, 0.045) - 0.01, 7.0);
        float glove = length(vec3(k.x, k.y, k.z)) - 0.205;
        glove = soft(glove, length(k - a * 0.075 - vec3(0.0, 0.02, 0.0)) - 0.185, 0.08);
        glove = soft(glove, rod(k, vec3(-0.02, 0.13, -0.10 * side), vec3(0.13, 0.12, -0.12 * side), 0.07), 0.05);
        add(glove, id + 2.0);
    }
}
vec2 map(vec3 p) {
    best = vec2(p.y, 1.0);
    vec3 q = vec3(abs(p.x), p.y, p.z);
    float d = 100.0;
    // the ropes, a little slack, and the padded posts
    float y = p.y - 0.62;
    y -= 0.5 * clamp(floor(y / 0.5 + 0.5), 0.0, 2.0);
    float back = length(vec2(y + 0.02 * cos(p.x * 0.34), p.z + 2.35)) - 0.042;
    float side = max(length(vec2(q.x - 5.2, y + 0.02 * cos(p.z * 0.6))) - 0.042, p.z - 2.35);
    add(min(max(back, q.x - 5.2), side), 2.0 + 0.1 * clamp(floor((p.y - 0.62) / 0.5 + 0.5), 0.0, 2.0));
    vec3 c = vec3(q.x - 5.2, p.y, p.z + 2.35);
    add(box(c - vec3(-0.06, 1.0, 0.06), vec3(0.17, 0.82, 0.17), 0.07), 3.0);
    add(disc(length(c.xz), c.y - 1.0, 0.075, 1.02), 5.0);
    add(length(c - vec3(0.0, 2.08, 0.0)) - 0.13, 8.0);
    robot(p, u_a_where, u_a_hands, u_a_state, u_a_head, 10.0);
    robot(p, u_b_where, u_b_hands, u_b_state, u_b_head, 20.0);
    return best;
}
vec3 normal(vec3 p) {
    vec3 n = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float k = float(i);
        vec3 e = vec3(k == 0.0 || k == 3.0 ? 1.0 : -1.0, k > 1.5 ? 1.0 : -1.0, k == 1.0 || k == 3.0 ? 1.0 : -1.0);
        n += e * map(p + e * 0.0025).x;
    }
    return normalize(n);
}
float shadow(vec3 p, vec3 l) {
    float t = 0.05;
    float k = 1.0;
    for (int i = 0; i < 20; i++) {
        float d = map(p + l * t).x;
        k = min(k, 10.0 * d / t);
        t += clamp(d, 0.05, 0.45);
        if (k < 0.02 || t > 4.5) break;
    }
    return clamp(k, 0.0, 1.0);
}
// the hall behind the ring: rows of people in the dark, the lights of their phones, flashes, the lamps under the roof
vec3 hall(vec3 rd) {
    vec2 a = vec2(atan(rd.x, -rd.z), rd.y);
    vec3 col = mix(vec3(0.030, 0.022, 0.075), vec3(0.075, 0.030, 0.14), smoothstep(-0.1, 0.5, a.y));
    float row = 0.0;
    for (int i = 0; i < 4; i++) {
        float k = float(i);
        float y = 0.215 - 0.062 * k;
        vec2 q = vec2(a.x * (17.0 - 2.5 * k) + k * 0.37, (a.y - y) * (17.0 - 2.5 * k));
        float n = floor(q.x);
        float r = hash(vec2(n, k));
        q.y -= 0.22 * abs(sin(u_view.y * (3.0 + 2.0 * r) + r * 30.0)) * (0.5 + u_hit.w * (1.0 - u_hit.z)) + 0.3 * r;
        q.x = fract(q.x) - 0.5;
        float man = min(length(q) - 0.25, max(abs(q.x) - 0.40 + 0.18 * smoothstep(-0.3, -0.7, q.y) * 0.0, q.y + 0.32));
        vec3 body = mix(vec3(0.10, 0.055, 0.22), vec3(0.055, 0.075, 0.24), r) * (0.45 + 0.22 * k) + vec3(0.10, 0.06, 0.16) * smoothstep(-0.1, 0.3, q.y);
        if (man < 0.0) col = body;
        // a phone held up
        vec2 ph = abs(q - vec2(0.30, 0.42)) - vec2(0.05, 0.085);
        if (r > 0.80 && max(ph.x, ph.y) < 0.0) col = vec3(0.65, 0.85, 1.0);
        float fl = hash(vec2(n * 1.7 + k * 9.0, floor(u_view.y * 7.0)));
        col += vec3(1.0, 0.97, 0.9) * step(0.988 - 0.05 * u_hit.w * (1.0 - u_hit.z), fl) * exp(-dot(q, q) * 9.0) * 1.8;
    }
    // lamps
    float lx = (a.x + 0.05) * 5.0;
    float ln = floor(lx);
    vec2 q = vec2(fract(lx) - 0.5, (a.y - 0.40) * 5.0);
    vec3 lamp = mod(ln, 2.0) < 0.5 ? vec3(0.35, 0.65, 1.0) : vec3(1.0, 0.45, 0.35);
    col += lamp * (1.6 * smoothstep(0.17, 0.12, length(q)) + 0.35 * exp(-dot(q, q) * 7.0));
    // their beams swing
    float sw = q.x + (q.y) * 0.55 * sin(u_view.y * 0.6 + ln * 2.1);
    if (q.y < 0.0) col += lamp * exp(-pow(abs(sw) / (0.10 - 0.10 * q.y), 2.0)) * 0.20 * exp(q.y * 0.65);
    return col * col * 1.7 + col * 0.12;
}
vec3 shade(vec3 p, vec3 rd, float id, vec3 n) {
    vec3 col = vec3(0.6);
    vec3 glow = vec3(0.0);
    float shine = 0.3;
    float metal = 0.0;
    float hard = 40.0;
    float who = floor(id / 10.0);
    float part = id - who * 10.0;
    vec4 st = who < 1.5 ? u_a_state : u_b_state;
    if (who < 0.5) {
        if (part < 1.5) {
            col = vec3(0.40, 0.46, 0.58);
            float r = length(p.xz * vec2(1.0, 1.15));
            col = mix(col, vec3(0.95, 0.75, 0.25), smoothstep(0.03, 0.0, abs(r - 1.75) - 0.05));
            // a flash in the middle
            vec2 k = p.xz * vec2(1.0, 1.15);
            float z = abs(k.x + 0.35 * k.y + 0.28 * (k.y > 0.0 ? 1.0 : -1.0)) - 0.42 * (1.0 - abs(k.y) / 1.25);
            if (abs(k.y) < 1.25) col = mix(col, vec3(0.95, 0.75, 0.25), smoothstep(0.02, 0.0, z) * 0.9);
            col = mix(col, vec3(0.12, 0.17, 0.42), smoothstep(-0.02, 0.0, max(abs(p.x) - 4.6, abs(p.z) - 1.95)));
            col *= 0.94 + 0.10 * hash(floor(p.xz * 40.0));
            shine = 0.35; hard = 60.0;
        }
        else if (part < 2.9) col = part < 2.05 ? vec3(0.10, 0.35, 0.95) : (part < 2.15 ? vec3(0.95) : vec3(0.95, 0.12, 0.10));
        else if (part < 3.5) col = p.x < 0.0 ? vec3(0.10, 0.35, 0.95) : vec3(0.95, 0.12, 0.10);
        else if (part < 4.5) { col = vec3(0.10, 0.105, 0.13); metal = 0.6; shine = 0.7; }
        else if (part < 5.5) { col = vec3(0.62, 0.66, 0.74); metal = 1.0; shine = 1.0; }
        else if (part < 6.5) { col = vec3(0.012, 0.014, 0.03); shine = 1.3; hard = 90.0; }
        else if (part < 7.5) col = vec3(0.95);
        else { col = vec3(1.0, 0.72, 0.20); metal = 1.0; shine = 1.1; }
    } else {
        vec3 main = who < 1.5 ? vec3(0.05, 0.28, 0.95) : vec3(0.95, 0.10, 0.045);
        vec3 lit = who < 1.5 ? vec3(0.25, 0.85, 1.0) : vec3(1.0, 0.72, 0.18);
        if (part < 1.5) { col = main; shine = 0.95; hard = 80.0; }
        else if (part < 2.5) { col = mix(main, vec3(1.0), 0.10); shine = 0.7; glow = lit * st.w * 0.9; }
        else if (part < 3.5) { col = vec3(0.0); glow = lit * 2.4 * (1.0 - 0.85 * st.z); }
        else if (part < 4.5) { col = vec3(0.0); glow = lit * (0.9 + 0.5 * sin(u_view.y * 4.0 + who) + st.w * 2.0) * (1.0 - 0.9 * st.z); }
        else { col = vec3(1.0, 0.80, 0.30); if (who < 1.5) col = vec3(0.90, 0.95, 1.0); shine = 0.9; }
        glow += vec3(1.0, 0.85, 0.7) * st.y * st.y * 0.55;
    }
    float dark = clamp(map(p + n * 0.14).x / 0.14, 0.0, 1.0) * 0.65 + 0.35;
    vec3 l = normalize(vec3(-0.30, 1.0, 0.62));
    float s = shadow(p + n * 0.015, l);
    vec3 light = vec3(0.16, 0.17, 0.30) * (0.65 + 0.35 * n.y) + vec3(1.0, 0.94, 0.84) * 1.9 * max(dot(n, l), 0.0) * s;
    light += vec3(0.25, 0.45, 1.0) * 0.75 * max(dot(n, normalize(vec3(-0.9, 0.35, -0.5))), 0.0);
    light += vec3(1.0, 0.30, 0.45) * 0.75 * max(dot(n, normalize(vec3(0.9, 0.35, -0.5))), 0.0);
    // the blow lights everything near it
    vec3 v = vec3(u_hit.xy, 0.35) - p;
    float r = dot(v, v);
    light += vec3(1.0, 0.70, 0.30) * 5.0 * u_hit.w * (1.0 - u_hit.z) * (1.0 - u_hit.z) * max(dot(n, v) / sqrt(r + 0.001) * 0.7 + 0.3, 0.0) / (1.0 + 2.5 * r);
    vec3 m = reflect(rd, n);
    vec3 air = mix(vec3(0.05, 0.05, 0.13), vec3(0.30, 0.34, 0.60), smoothstep(-0.1, 0.9, m.y));
    air += vec3(1.0, 0.96, 0.9) * smoothstep(0.80, 0.88, m.y) * smoothstep(0.62, 0.55, abs(m.x)) * 1.3;            // a long lamp above, seen in the paint
    air += vec3(0.25, 0.5, 1.0) * smoothstep(0.5, 0.95, -m.x) * 0.5 + vec3(1.0, 0.3, 0.4) * smoothstep(0.5, 0.95, m.x) * 0.5;
    float edge = pow(1.0 - max(dot(n, -rd), 0.0), 4.0);
    vec3 gloss = vec3(1.0, 0.95, 0.88) * pow(max(dot(n, normalize(l - rd)), 0.0), hard) * 1.2 * s;
    return col * light * dark * mix(1.0, 0.45, metal) + air * mix(vec3(0.05 + 0.40 * edge), col, metal) * shine * dark + gloss * shine * mix(vec3(0.7), col, metal) + glow;
}
void main() {
    vec2 s = (v_uv * 2.0 - 1.0) * vec2(u_view.x, -1.0);
    float kick = u_hit.w * (1.0 - u_hit.z) * (1.0 - u_hit.z) * 0.035;
    vec3 ro = vec3(u_view.z + 0.25 * sin(u_view.y * 0.23), 1.55 + kick * sin(u_view.y * 60.0), 0.0) + vec3(u_turn.x, 0.0, u_turn.y) * u_view.w;
    vec3 w = normalize(vec3(u_view.z, 1.22, 0.0) - ro);
    vec3 u = normalize(cross(w, vec3(0.0, 1.0, 0.0)));
    vec3 v = cross(u, w);
    vec3 rd = normalize(w * 2.3 + u * s.x + v * s.y);
    float t = 0.0;
    float id = 0.0;
    for (int i = 0; i < 90; i++) {
        vec2 h = map(ro + rd * t);
        if (h.x < 0.0012 * t) { id = h.y; break; }
        t += h.x * 0.95;
        if (t > 24.0) break;
    }
    vec3 p = ro + rd * t;
    vec3 col;
    if (id > 0.5 && !(id < 1.5 && (p.z < -2.9 || abs(p.x) > 5.9))) col = shade(p, rd, id, normal(p));
    else {
        col = hall(rd);
        if (id > 0.5 && p.z > -3.0) col = vec3(0.05, 0.06, 0.16);
    }
    // haze under the lamps
    col += vec3(0.10, 0.10, 0.22) * smoothstep(3.0, 14.0, min(t, 14.0)) * 0.10;
    // the star of a blow
    if (u_hit.w > 0.01 && u_hit.z < 1.0) {
        vec3 a = vec3(u_hit.xy, 0.30) - ro;
        float k = dot(a, w);
        vec2 q = (s - vec2(dot(a, u), dot(a, v)) / k * 2.3) * k / 2.3;
        float r = length(q);
        float g = atan(q.y, q.x);
        float big = (0.35 + 0.75 * u_hit.w) * (0.35 + 0.65 * sqrt(u_hit.z));
        float rays = 0.45 + 0.55 * pow(abs(cos(g * 4.0 + 0.6)), 7.0) + 0.25 * pow(abs(cos(g * 5.5 + 2.0)), 9.0);
        float fade = 1.0 - u_hit.z;
        col += vec3(1.0, 0.80, 0.35) * smoothstep(big * rays, big * rays * 0.45, r) * fade * 2.4;
        col += vec3(1.0, 0.95, 0.8) * smoothstep(0.05, 0.0, abs(r - big * 1.25) - 0.01) * fade * fade * 0.9;
        // sparks fly off
        for (int i = 0; i < 9; i++) {
            float n = float(i);
            float an = n * 2.4 + 0.3;
            vec2 o = vec2(cos(an), sin(an)) * (0.4 + 1.4 * hash(vec2(n, 3.0))) * sqrt(u_hit.z) * (0.6 + u_hit.w) - vec2(0.0, 0.9 * u_hit.z * u_hit.z);
            col += vec3(1.0, 0.65, 0.2) * smoothstep(0.045, 0.01, length(q - o)) * fade * 2.2;
        }
    }
    col *= 1.25;
    col = col / (1.0 + max(max(col.r, col.g), col.b) * 0.38);
    col = pow(max(col, 0.0), vec3(0.52));
    col *= 1.0 - 0.55 * dot(v_uv - 0.5, v_uv - 0.5);
    gl_FragColor = vec4(col + (hash(v_uv * 917.0 + fract(u_view.y)) - 0.5) / 255.0, 1.0);
}
