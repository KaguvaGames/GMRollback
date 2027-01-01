// How far things are in one direction, as a colour: for the shadows
precision highp float;
varying vec3 v_pos;
varying vec3 v_normal;
varying vec4 v_colour;
uniform vec3 u_mid;
uniform vec3 u_dir;
void main()
{
    float d = clamp(0.5 - dot(v_pos - u_mid, u_dir) / 30.0, 0.0, 0.9999) + v_normal.x * 0.0 + v_colour.a * 0.0;
    vec3 c = fract(d * vec3(1.0, 255.0, 65025.0));
    gl_FragColor = vec4(c.x - c.y / 255.0, c.y - c.z / 255.0, c.z, 1.0);
}
