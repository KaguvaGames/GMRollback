precision highp float;
varying vec3 v_pos;
varying vec3 v_normal;
varying vec4 v_colour;      // alpha: how much of the part's own colour it takes
uniform vec4 u_colour;      // the part's colour, and how much it glows by itself
uniform vec4 u_mat;         // shine, how hard, 1: rough stone
uniform vec3 u_eye;
uniform vec3 u_mid;         // the middle of the island
uniform vec3 u_sun;         // to the sun, and the two directions of the map of its shadows
uniform vec3 u_sunx;
uniform vec3 u_suny;
uniform vec4 u_lamp;        // a second light in the island's colour
uniform sampler2D u_shade;  // how far from the sun the first thing is
uniform sampler2D u_top;    // the same from straight above: for the soft darkness between things

float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float unpack(vec4 c) { return dot(c.rgb, vec3(1.0, 1.0 / 255.0, 1.0 / 65025.0)); }
vec3 sky(vec3 d)
{
    float h = d.y;
    vec3 c = mix(vec3(0.95, 0.34, 0.20), vec3(0.20, 0.13, 0.52), smoothstep(-0.02, 0.42, h));
    c = mix(c, vec3(0.03, 0.07, 0.30), smoothstep(0.30, 0.95, h));
    return mix(c, vec3(0.34, 0.17, 0.40), smoothstep(0.02, -0.30, h));
}
void main()
{
    vec3 n = normalize(v_normal);
    vec3 e = normalize(u_eye - v_pos);
    if (dot(n, e) < 0.0) n = -n;
    float edge = pow(1.0 - max(dot(n, e), 0.0), 3.0);
    vec3 own = mix(v_colour.rgb * v_colour.rgb, u_colour.rgb, v_colour.a);
    vec3 q = v_pos - u_mid;
    if (u_mat.z > 0.5)
    {
        // layers of stone, grass that hangs over the edge
        float k = sin(q.y * 7.0 + 1.5 * sin(atan(q.z, q.x) * 5.0)) * 0.5 + 0.5;
        own *= 0.72 + 0.38 * k;
    }
    // the sun's shadow: nine points around
    float s = 0.0;
    vec2 uv = vec2(0.5 + dot(q, u_sunx) / 15.0, 0.5 - dot(q, u_suny) / 15.0);
    float far = 0.5 - dot(q, u_sun) / 30.0 - 0.0022 - 0.004 * (1.0 - max(dot(n, u_sun), 0.0));
    float spin = hash(gl_FragCoord.xy) * 6.28;
    for (int i = 0; i < 9; i++)
    {
        float a = float(i) * 2.4 + spin;
        vec2 o = vec2(cos(a), sin(a)) * sqrt((float(i) + 0.5) / 9.0) * 0.0035;
        s += step(far, unpack(texture2D(u_shade, uv + o)));
    }
    s /= 9.0;
    if (abs(uv.x - 0.5) > 0.49 || abs(uv.y - 0.5) > 0.49) s = 1.0;
    // how much of the sky the things around leave free
    float free = 0.0;
    vec2 tv = vec2(0.5 + q.x / 15.0, 0.5 - q.z / 15.0);
    float own_y = q.y + n.y * 0.05;
    for (int i = 0; i < 10; i++)
    {
        float a = float(i) * 2.4 + spin;
        float r = 0.10 + 0.55 * (float(i) + 0.5) / 10.0;
        float y = (0.5 - unpack(texture2D(u_top, tv + (vec2(cos(a), -sin(a)) * r + vec2(n.x, -n.z) * 0.18) / 15.0))) * 30.0;
        free += 1.0 - clamp((y - own_y) / r * 0.9, 0.0, 1.0);
    }
    free = mix(0.28, 1.0, free / 10.0);
    vec3 m = reflect(-e, n);
    float d = max(dot(n, u_sun), 0.0) * s;
    vec3 light = vec3(1.0, 0.80, 0.58) * 2.0 * d;
    light += mix(vec3(0.50, 0.26, 0.42), vec3(0.34, 0.40, 0.90), n.y * 0.5 + 0.5) * 0.62 * free;
    light += u_lamp.rgb * u_lamp.a * max(dot(n, normalize(vec3(0.0, 0.5, 3.0) - q * vec3(1.0, 1.0, 1.0) + vec3(0.0, 2.5, 0.0))), 0.0) * free * 0.5;
    light += vec3(1.0, 0.55, 0.45) * 0.8 * pow(1.0 - max(dot(n, e), 0.0), 2.5) * max(dot(n, normalize(vec3(0.7, 0.3, 0.8))), 0.0) * free;
    vec3 c = own * light;
    c += sky(m) * (0.05 + 0.75 * edge) * u_mat.x * mix(free, 1.0, 0.2);
    c += vec3(1.0, 0.90, 0.75) * pow(max(dot(m, u_sun), 0.0), u_mat.y) * u_mat.x * 2.2 * s;
    c += own * u_colour.a * v_colour.a;
    // the air between, and the clouds below
    float t = length(u_eye - v_pos);
    c = mix(c, vec3(0.72, 0.30, 0.34), 1.0 - exp(-max(t - length(u_eye) - 6.0, 0.0) * 0.010));
    c = mix(c, vec3(0.44, 0.24, 0.46), smoothstep(-3.5, -9.5, v_pos.y));
    c = c / (1.0 + max(max(c.r, c.g), c.b) * 0.28);
    c = pow(max(c * 1.12, 0.0), vec3(0.50));
    gl_FragColor = vec4(c, clamp(u_colour.a * v_colour.a * 0.5, 0.0, 1.0));
}
