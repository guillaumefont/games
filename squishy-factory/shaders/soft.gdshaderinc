// Up to four finger dents, a squash and a sideways lean (scripts/soft.gd fills these).
uniform vec4 dent_at[4];    // where, and how deep
uniform vec4 dent_dir[4];   // towards the inside, and how wide
uniform vec3 squash = vec3(1.0, 1.0, 0.0);
uniform float ground = -0.5;

vec3 soft(vec3 p) {
	vec3 q = p;
	for (int i = 0; i < 4; i++) {
		float d = dent_at[i].w;
		if (abs(d) < 0.0005) continue;
		vec3 v = p - dent_at[i].xyz, a = dent_dir[i].xyz;
		float l = length(v) / dent_dir[i].w, w = exp(-l * l), ring = exp(-(l - 1.35) * (l - 1.35) * 4.0);
		q += a * d * w + (v - a * dot(v, a)) * ring * d * 0.28 - a * ring * d * 0.14;
		float c = dot(p, a);
		q += -a * c * d * 0.16 + (p - a * c) * d * 0.09;
	}
	q.y = ground + (q.y - ground) * squash.y;
	q.xz *= squash.x;
	q.x += (q.y - ground) * squash.z;
	q.y = max(q.y, ground);
	return q;
}
