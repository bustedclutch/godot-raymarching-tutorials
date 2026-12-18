shader_type spatial;
render_mode unshaded;

#include "res://public/noise_in_raymarched_space/worley_noise.gdshaderinc"

const int MAX_MARCH_STEPS = 64;
const float MAX_MARCH_DISTANCE = 20.0;
const float SURFACE_EPSILON = 0.001;
const int MAX_SHADOW_STEPS = 32; //Add max march steps for shadows
const float MAX_SHADOW_DISTANCE = 10.0; //Add max march distance for shadows

uniform float epsilon_shift_multiplier = 10.0;

const vec3 light_direction = vec3(1.0, 1.0, 1.0);
const float camera_focal_length = 1.3032253;

uniform vec3 camera_pos;
uniform mat3 camera_basis;
uniform vec3 marble1_pos;
uniform vec3 marble2_pos;
uniform vec3 marble3_pos;
uniform vec3 game_floor_pos;
uniform vec3 game_floor_size;

uniform vec3 marble1_color : source_color = vec3(1.0, 0.0, 0.0);
uniform vec3 marble2_color : source_color = vec3(0.0, 1.0, 0.0);
uniform vec3 marble3_color : source_color = vec3(0.0, 0.0, 1.0);
uniform vec3 game_floor_color : source_color = vec3(1.0, 0.5, 0.0);

vec3 quantized_vec3(vec3 p) {
	return floor(p*100.0)/100.0;
}

float simple_hash_noise(vec3 p, float t) {
	return fract(sin(dot(p+t,vec3(13.74,71.89,31.92)))*1000.0);
}

vec2 min_n_mat(vec2 first_object_d_and_m, vec2 second_object_d_and_m){
	return
	(first_object_d_and_m.x < second_object_d_and_m.x)
	?
	first_object_d_and_m : second_object_d_and_m;
}

float get_distance_to_sphere(vec3 point_minus_origin, float r) {
	return length(point_minus_origin) - r;
}

float get_distance_to_box( vec3 point_minus_origin, vec3 box_dimensions )
{
  vec3 q = abs(point_minus_origin) - box_dimensions * 0.5;
  return length(max(q,0.0)) + min(max(q.x,max(q.y,q.z)),0.0);
}

vec2 get_scene_distance(vec3 point) {
	vec2 d = vec2(get_distance_to_sphere(point-marble1_pos, 0.5), 1);
	d = min_n_mat(d, vec2(get_distance_to_sphere(point-marble2_pos, 0.5), 2));
	d = min_n_mat(d, vec2(get_distance_to_sphere(point-marble3_pos, 0.5), 3));
	d = min_n_mat(d, vec2(get_distance_to_box(point-game_floor_pos,game_floor_size), 50));
	return d;
}

vec3 get_surface_normal(vec3 point) {
	float offset = 0.001;
	return normalize(vec3(
		get_scene_distance(point + vec3(offset, 0.0, 0.0)).x - get_scene_distance(point - vec3(offset, 0.0, 0.0)).x,
		get_scene_distance(point + vec3(0.0, offset, 0.0)).x - get_scene_distance(point - vec3(0.0, offset, 0.0)).x,
		get_scene_distance(point + vec3(0.0, 0.0, offset)).x - get_scene_distance(point - vec3(0.0, 0.0, offset)).x
	));
}

////An example with blanks to try filling in.
//float shadow_march(vec3 hit_location, vec3 hit_normal){
	//vec3 shadow_ray_origin =
	//vec3 shadow_ray_direction =
	//float shadow_distance =
	//for (int step = 0; step < MAX_SHADOW_STEPS; step++){
		//
	//}
//}

float shadow_march(vec3 hit_location, vec3 hit_normal){
	vec3 shadow_ray_origin = hit_location + (hit_normal * (SURFACE_EPSILON * epsilon_shift_multiplier));
	vec3 shadow_ray_direction = normalize(light_direction);
	float shadow_distance = 0.0;
	for (int step = 0; step < MAX_SHADOW_STEPS; step++){
		vec3 current_position = shadow_ray_origin + shadow_ray_direction * shadow_distance;
		float safe_distance_to_march = get_scene_distance(current_position).x;
		if (safe_distance_to_march < SURFACE_EPSILON){
			return 0.0;
		}
		else{
			shadow_distance += safe_distance_to_march;
		}
		if (shadow_distance > MAX_SHADOW_DISTANCE){
			return 1.0;
		}
	}
	return 1.0;
}

void fragment() {
	vec2 screen_uv = UV * 2.0 - vec2(1.0);
	screen_uv = screen_uv*vec2(1.0,-1.0);

	vec3 ray_origin = camera_pos;
	vec3 ray_direction = normalize(camera_basis*(vec3(screen_uv, -camera_focal_length)));

	vec2 distance_to_surface = vec2(0.0, 0.0);

	float total_distance = 0.0;

	for (int step = 0; step < MAX_MARCH_STEPS; step++) {
		vec3 current_position = ray_origin + ray_direction * total_distance;
		distance_to_surface = get_scene_distance(current_position);
		if (distance_to_surface.x < SURFACE_EPSILON || total_distance > MAX_MARCH_DISTANCE) {
			break;
		}
		total_distance += distance_to_surface.x;
	}

	if (distance_to_surface.x < SURFACE_EPSILON) {
		vec3 surface_position = ray_origin + ray_direction * total_distance;
		vec3 surface_normal = get_surface_normal(surface_position);
		float diffuse = clamp(dot(normalize(surface_normal), normalize(light_direction)), 0.0, 1.0);
		//Just the two below lines are all that's needed to pull in the shadow march.
		float shadow = shadow_march(surface_position, surface_normal); // Declare shadow amount
		diffuse *= shadow; //Adjust diffuse light amount by shadow
		//Ambient light
		diffuse = clamp(diffuse, 0.1, 1.0);

		switch (int(distance_to_surface.y)) {
			case 1: ALBEDO = diffuse*marble1_color; ALPHA=1.0; break;
			case 2: ALBEDO = diffuse*marble2_color; ALPHA=1.0; break;
			case 3: ALBEDO = diffuse*marble3_color; ALPHA=1.0; break;
			case 50: ALBEDO = diffuse*game_floor_color*worley_noise(surface_position);
				ALPHA=1.0; break;
			default: ALBEDO = vec3(diffuse); ALPHA=1.0; break;
		}
	} else {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	}
}
