// The light around bright things. u_job: 0 takes what glows and blurs it sideways, 1 blurs it downwards, 2 adds it to the picture
precision highp float;
varying vec2 v_uv;
uniform vec4 u_job;         // the job, one point of the picture sideways or down, and how bright
uniform sampler2D u_soft;
void main()
{
    if (u_job.x > 1.5)
    {
        vec3 c = texture2D(gm_BaseTexture, v_uv).rgb;
        vec3 g = texture2D(u_soft, v_uv).rgb;
        c = 1.0 - (1.0 - c) * (1.0 - min(g * u_job.w, 1.0));
        c *= 1.0 - 0.42 * dot(v_uv - 0.5, v_uv - 0.5);
        gl_FragColor = vec4(c, 1.0);
        return;
    }
    vec3 s = vec3(0.0);
    for (int i = -8; i <= 8; i++)
    {
        float k = float(i);
        vec4 c = texture2D(gm_BaseTexture, v_uv + u_job.yz * k * 1.6);
        s += (u_job.x < 0.5 ? c.rgb * c.a : c.rgb) * exp(-k * k * 0.045);
    }
    gl_FragColor = vec4(s * 0.145, 1.0);
}
