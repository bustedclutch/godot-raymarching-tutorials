shader_type spatial; //Identifies the shader as a 3D shader
render_mode unshaded; //Prevents Godot from shading the quad itself

#include "res://public/noise_in_raymarched_space/worley_noise.gdshaderinc"

const int MAX_MARCH_STEPS = 64; //Max number of steps for the march before declaring a miss
const float MAX_MARCH_DISTANCE = 20.0; //Max distance marched rays can travel before declaring a miss
const float SURFACE_EPSILON = 0.001; //Threshold below which the raymarch considers something a hit

const vec3 light_direction = vec3(1.0, 1.0, 1.0); //Unintuitive; this is the direction to FACE the sun
const float camera_focal_length = 1.3032253; //My earlier Chapter 3 provides the proof of focal length
//const vec3 camera_position = vec3(0.0, 0.0, 3.0); //Replaced with the camera_pos uniform; this is dead code.

//The below uniforms are declared so that Godot's script can push values from its "real world" physics engine.
uniform vec3 camera_pos; //The camera's position, shipped in from gdscript
uniform mat3 camera_basis; //A basis is rotation plus scale
uniform vec3 marble1_pos;
uniform vec3 marble2_pos;
uniform vec3 marble3_pos;
//Notably, the spheres are not getting their basis shipped into the shader constantly via gdscript.
uniform vec3 game_floor_pos;
uniform vec3 game_floor_size;

uniform vec3 marble1_color : source_color = vec3(1.0, 0.0, 0.0);
uniform vec3 marble2_color : source_color = vec3(0.0, 1.0, 0.0);
uniform vec3 marble3_color : source_color = vec3(0.0, 0.0, 1.0);
uniform vec3 game_floor_color : source_color = vec3(1.0, 0.5, 0.0);
//The "source_color" type hint gives us a cute color selector in the Godot Inspector panel.

//Quantizing a value, in visual terms, pixellates it. If you want to see it as a graph, check the
//floor() function in Desmos or Graphtoy. Quantizing has many uses, including stabilizing noise. Will
//it remain useful when deploying genuinely three-dimensional Worley noise?
vec3 quantized_vec3(vec3 p) {
	return floor(p*100.0)/100.0;
}

//This is the TV-static hash noise that's getting the boot.
//Note that it accepts a vec3 and returns a float. This should make the replacement relatively
//straightforward, since the Worley noise we coded before receives X, Y, and Z as inputs,
//making for an easy conversion to accepting a vec3 as a parameter.
//Will we code it to produce a float output or a vec3 output?
float simple_hash_noise(vec3 p, float t) {
	return fract(sin(dot(p+t,vec3(13.74,71.89,31.92)))*1000.0);
}

//This function received the distance to, and material of, two objects. It then returns
//the distance and material code of whichever object had the smallest distance. Thus why the less-than
//comparison only runs on the x component.
vec2 min_n_mat(vec2 first_object_d_and_m, vec2 second_object_d_and_m){
	return
	(first_object_d_and_m.x < second_object_d_and_m.x)
	?
	first_object_d_and_m : second_object_d_and_m;
}

//An SDF for a sphere. Íñigo Quílez' website remains the reference the below SDF's;
//experiment with adding new shapes. 
float get_distance_to_sphere(vec3 point_minus_origin, float r) {
	return length(point_minus_origin) - r;
}

float get_distance_to_box( vec3 point_minus_origin, vec3 box_dimensions )
{
  vec3 q = abs(point_minus_origin) - box_dimensions * 0.5;
  return length(max(q,0.0)) + min(max(q.x,max(q.y,q.z)),0.0);
}

//The various objects, along with their positions and sizes, get declared here. This is one of the
//key sections to identify when trying to read another person's raymarcher. If the question is:
//"Where the hell are all the shapes?" Well, there's a good chance it'll look something like this.
//There's a chain of min_n_mat functions (described above) which each add another shape.
//The raymarcher is perpetutally interested in knowing the smallest distance, and on the primary
//march, the material. 
//Many raymarchers will break these up into sections for efficiency, so that a ray in one large
//area is only considering the shapes within that large area; you'll see this in IQ's marchers.
//The material ID of the game floor is 50. This will matter later, since material 50 needs
//to be replaced with the new noise pattern.
vec2 get_scene_distance(vec3 point) {
	vec2 d = vec2(get_distance_to_sphere(point-marble1_pos, 0.5), 1);
	d = min_n_mat(d, vec2(get_distance_to_sphere(point-marble2_pos, 0.5), 2));
	d = min_n_mat(d, vec2(get_distance_to_sphere(point-marble3_pos, 0.5), 3));
	d = min_n_mat(d, vec2(get_distance_to_box(point-game_floor_pos,game_floor_size), 50)); //Current noise is material ID 50.
	return d;
}

//This is the inefficient, six-calculation normal function. As mentioned elsewhere, there's a 
//four-calculation version (visible in IQ's examples) that runs faster and can look better. 
//I've chosen the slow/bad version because you can do this math in two-dimensional space with a
//pen and paper to understand how it works. 
vec3 get_surface_normal(vec3 point) {
	float offset = 0.001;
	return normalize(vec3(
		get_scene_distance(point + vec3(offset, 0.0, 0.0)).x - get_scene_distance(point - vec3(offset, 0.0, 0.0)).x,
		get_scene_distance(point + vec3(0.0, offset, 0.0)).x - get_scene_distance(point - vec3(0.0, offset, 0.0)).x,
		get_scene_distance(point + vec3(0.0, 0.0, offset)).x - get_scene_distance(point - vec3(0.0, 0.0, offset)).x
	));
}

void fragment() {
	vec2 screen_uv = UV * 2.0 - vec2(1.0); //The classic conversion of a UV from a 0-1 range to a -1 to +1 range.
	screen_uv = screen_uv*vec2(1.0,-1.0); //Inverts the Y axis, so that Y is "up".

	vec3 ray_origin = camera_pos; //The rays are naturally fired from the camera.
	vec3 ray_direction = normalize(camera_basis*(vec3(screen_uv, -camera_focal_length))); //The ray
	// is fired toward our imaginary viewing window, and the directions of each ray is based on the
	// uv coordinate of the quad. This allows one shader to produce a different, correct-perspective
	// pixel for every pixel on the screen, with the same code. 

	vec2 distance_to_surface = vec2(0.0, 0.0); //Declared for use later; stores the distance in
	// the X component and the material in the Y component. We'll have to pay attention for when
	// the Y component pulls in the noise for the ground to replace it.

	float total_distance = 0.0; //Also declared for use later; tracks the total distance the primary
	// ray has marched, because when it reaches the max distance, the ray needs to declare a miss.
	
	//The raymarcher begins.
	for (int step = 0; step < MAX_MARCH_STEPS; step++) { //The classic raymarcher opener.
		vec3 current_position = ray_origin + ray_direction * total_distance; 
		distance_to_surface = get_scene_distance(current_position); //Invokes the helper that 
		//combines the SDF's for all the objects in the scene.
		if (distance_to_surface.x < SURFACE_EPSILON || total_distance > MAX_MARCH_DISTANCE) {
			break; //Escape the for loop when there's either a hit or the max marching distance is reached.
		}
		total_distance += distance_to_surface.x; //...otherwise, add the minimum possible march 
		//distance and keep looping.
	}

	if (distance_to_surface.x < SURFACE_EPSILON) { //The below addresses hit events.
		vec3 surface_position = ray_origin + ray_direction * total_distance; //Where's the hit?
		vec3 surface_normal = get_surface_normal(surface_position); //What's the normal at the hit?
		float diffuse = clamp(dot(normalize(surface_normal), normalize(light_direction)), 0.0, 1.0);
		//The standard lambertian diffuse lighting model, which is a clamped dot product. Lots of
		//tutorials about that online if you've forgotten.

//Finally, we reach the section that will need a change, which is the materials section.
		switch (int(distance_to_surface.y)) {
			case 1: ALBEDO = diffuse*marble1_color; ALPHA=1.0; break;
			case 2: ALBEDO = diffuse*marble2_color; ALPHA=1.0; break;
			case 3: ALBEDO = diffuse*marble3_color; ALPHA=1.0; break;
			//case 50: ALBEDO = diffuse*game_floor_color*simple_hash_noise(quantized_vec3(surface_position), 1.0);
			//case 50: ALBEDO = diffuse*game_floor_color*worley_noise(quantized_vec3(surface_position));
			case 50: ALBEDO = diffuse*game_floor_color*worley_noise(surface_position);
				ALPHA=1.0; break; //Material 50 does a couple of things:
				//1. It multiplies by the lambertian diffuse value.
				//2. Multiplies by the Worley noise.
					//2a. That Worley noise receives the raw position, no quantizing needed.
				//3. There is no 3. That's it. Fun fact: vec3's in shader code can be multiplied by
				//	 floats or vec3's. vec3 * vec3 does a component-wise multiplication, and not
				//	 a dot-product. This means our code switch-out will be quite simple, regardless
				//	 of whether we have the Worley noise function produce a vec3 or a float.
				//	 As a reminder, technical artist  Freya Holmér described in her online talk how geometric-
				//	 multiplying vec3's by other vec3's produces a quaternion, which is very 
				//	 exciting; if you find all of this shader code both A. Fun and 2. Easy, then
				//	 you might consider what graphical representations could be produced from this.
			default: ALBEDO = vec3(diffuse); ALPHA=1.0; break; //A default is provided. In real
			//game development, your default could be a very obnoxious and bright material,
			//so that you can spot objects that are missing materials.
		}
	} else { //It's worth dwelling on and remembering precisely what the else logic does (and does
		// not) do. Here, because of the way the preceding if logic is construction, the "else"
		// covers *everything* that isn't a hit. This is often *not* the logic tree you want, as
		// there are actually *three* possible outcomes, not *two*, for a primary march. The hit is
		// the case explicitly addressed above. But this else statement conflates two possibilities:
		// 1. A ray that missed because it ran out of steps
		// 2. A ray that missed because it ran out of distance
		// You can branch this into two outcomes, so that the "too many steps" appears as an
		// obnoxious troubleshooting color, which allows you to troubleshoot your max step limit
		// or other efficiency tweaks.
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	}
}
