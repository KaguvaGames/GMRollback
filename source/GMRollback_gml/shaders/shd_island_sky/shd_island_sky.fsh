// The sky around "Spin island": an evening sun over a sea of clouds
precision highp float;
varying vec2 v_uv;
uniform vec4 u_view;        // aspect, seconds, 1 / tan(half of the height's angle)
uniform vec3 u_eye;
uniform vec3 u_x;           // the camera's right, up and forward
uniform vec3 u_y;
uniform vec3 u_z;
uniform vec3 u_sun;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p)
{
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float cloud(vec2 p)
{
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * noise(p); p = mat2(1.6, 1.2, -1.2, 1.6) * p + 3.7; a *= 0.5; }
    return v;
}
void main()
{
    vec2 s = (v_uv * 2.0 - 1.0) * vec2(u_view.x, -1.0);
    vec3 d = normalize(u_z * u_view.z + u_x * s.x + u_y * s.y);
    vec3 warm = vec3(0.95, 0.34, 0.20);
    vec3 c = mix(warm, vec3(0.20, 0.13, 0.52), smoothstep(-0.02, 0.42, d.y));
    c = mix(c, vec3(0.03, 0.07, 0.30), smoothstep(0.30, 0.95, d.y));
    // the first stars
    vec2 q = d.xy / max(d.z, 0.2) * 90.0;
    float st = hash(floor(q));
    c += vec3(0.8, 0.85, 1.0) * step(0.985, st) * smoothstep(0.30, 0.05, length(fract(q) - 0.5)) * smoothstep(0.16, 0.5, d.y) * (0.5 + 0.5 * sin(u_view.y * 2.0 + st * 900.0));
    float k = max(dot(d, normalize(vec3(u_sun.x * 0.9, 0.13, 0.9))), 0.0);
    c += vec3(1.0, 0.45, 0.16) * (0.60 * pow(k, 14.0) + 0.8 * pow(k, 160.0)) + vec3(1.0, 0.9, 0.7) * smoothstep(0.9988, 0.9992, k) * 1.5;
    // thin high clouds
    if (d.y > 0.01)
    {
        vec2 p = d.xz / (d.y + 0.12);
        float v = smoothstep(0.50, 0.85, cloud(p * vec2(0.8, 2.0) + u_view.y * 0.006));
        c = mix(c, vec3(0.95, 0.42, 0.42) + vec3(0.35, 0.2, 0.05) * pow(k, 6.0), v * 0.6 * smoothstep(0.01, 0.16, d.y));
    }
    // the sea of clouds: a few layers, lit from the side
    for (int i = 0; i < 5; i++)
    {
        float y = -14.0 + float(i) * 1.1;
        if (d.y > -0.004) break;
        float t = (y - u_eye.y) / d.y;
        vec2 p = (u_eye + d * t).xz * 0.055 + vec2(u_view.y * 0.02, 0.0);
        float v = cloud(p);
        float w = cloud(p + u_sun.xz * 0.28);
        float here = smoothstep(0.30 + 0.065 * float(i), 0.48 + 0.065 * float(i), v);
        vec3 l = mix(vec3(0.16, 0.10, 0.34), vec3(0.90, 0.40, 0.46), clamp(0.42 + (v - w) * 2.4 + 0.11 * float(i), 0.0, 1.0));
        l = mix(l, warm, 1.0 - exp(-t * 0.0042));
        c = mix(c, l, i == 0 ? 1.0 : here * 0.85);
    }
    c = c / (1.0 + max(max(c.r, c.g), c.b) * 0.28);
    c = pow(max(c * 1.12, 0.0), vec3(0.50));
    gl_FragColor = vec4(c + (hash(v_uv * 917.0) - 0.5) / 255.0, 0.0);
}
