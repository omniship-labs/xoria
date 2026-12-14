// The one wind of a land. Every swaying material includes it, so a gust
// reaches each plant in turn as it rolls across.
const vec3 WIND_DIR = vec3(0.928, 0.0, 0.371);

float wind_gust(vec3 world, float time) {
	float along = dot(world, WIND_DIR);
	float wave = sin(time * 1.5 - along * 0.55) + 0.3 * sin(time * 2.9 - along * 1.1);
	float calm = 0.7 + 0.3 * sin(time * 0.45 - along * 0.14);
	return calm * (0.45 + 0.75 * wave); // leans downwind, swings a little back
}
