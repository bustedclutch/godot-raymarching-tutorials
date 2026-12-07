shader_type spatial;
render_mode unshaded;

uniform float scale = 3.0;
const float MAX_DISTANCE = 10.0;
uniform float f0 = -1.;
uniform float f1 = 1.;
uniform float f2 = 0.;
uniform float f3 = 0.;
uniform float f4 = 0.;
uniform float exponent = 1.;
uniform float normalize_factor = 1.;
uniform bool normalized_bool = false;
uniform float z_source = 0.5;

void winners_podium(float input_distance, inout float distance_array[5]){
	if (input_distance < distance_array[0]){
		distance_array[4]=distance_array[3];
		distance_array[3]=distance_array[2];
		distance_array[2]=distance_array[1];
		distance_array[1]=distance_array[0];
		distance_array[0]=input_distance;}
	else if (input_distance < distance_array[1]){
		distance_array[4]=distance_array[3];
		distance_array[3]=distance_array[2];
		distance_array[2]=distance_array[1];
		distance_array[1]=input_distance;}
	else if (input_distance < distance_array[2]){
		distance_array[4]=distance_array[3];
		distance_array[3]=distance_array[2];
		distance_array[2]=input_distance;}
	else if (input_distance < distance_array[3]){
		distance_array[4]=distance_array[3];
		distance_array[3]=input_distance;}
	else if (input_distance < distance_array[4]){
		distance_array[4]=input_distance;}
	}

vec2 local_space_uv_coordinate(vec2 xy){
	return vec2(fract(xy.x), fract(xy.y));
}



uint grid_id_x(vec2 xy){
	float x_vec = xy.x;
	float x_floor = floor(x_vec);
	return uint(int(x_floor));
}
uint grid_id_y(vec2 xy){
	float y_vec = xy.y;
	float y_floor = floor(y_vec);
	return uint(int(y_floor));
}
	
vec3 random_point_light(vec2 xy, float local_scale, uint hashed_uint, float x_grid_id, float y_grid_id){
	uint combined_hash_uint = hashed_uint;
	uint x_uint = combined_hash_uint >> 16u;
	uint y_uint = combined_hash_uint &0xFFFFu;
	float x_normalized_hash = float(x_uint) / float(65536);
	float y_normalized_hash = float(y_uint) / float(65536);
	vec2 coordinate_pos_in_global_space = vec2(x_grid_id+x_normalized_hash,y_grid_id+y_normalized_hash);
	vec2 scaled_current_position = xy; // * local_scale;
	float current_distance_to_point = abs(distance(coordinate_pos_in_global_space, scaled_current_position));
	vec3 light = vec3(step(current_distance_to_point, 0.08));
	return light;
}

uint combined_x_and_y_uint(uint x, uint y){
	x *= 0x27d4eb2du ; //multiply by a big random odd constant
	y *= 0x165667b1u ; //multiply by some other big random odd constant
	x &= 0xFFFFFFFFu ; //AND mask to prevent 64 bit CPU from diverging from 32 bit GPU
	y &= 0xFFFFFFFFu ; //AND mask to prevent 64 bit CPU from diverging from 32 bit GPU
	return x ^ y ; //return x combined with y using XOR
}

uint combined_x_and_y_and_z_uint(uint x, uint y, uint z){
	x *= 0x27d4eb2du ; //multiply by a big random odd constant
	y *= 0x165667b1u ; //multiply by some other big random odd constant
	z *= 0x9e3779b1u ; //Z gets multiplied by a third big random odd constant
	x &= 0xFFFFFFFFu ; //AND mask to prevent 64 bit CPU from diverging from 32 bit GPU
	y &= 0xFFFFFFFFu ; //AND mask to prevent 64 bit CPU from diverging from 32 bit GPU
	z &= 0xFFFFFFFFu ; //AND mask for Z as well
	return x ^ y ^ z ; //return x, y, and z combined via XOR
}

uint wellons_integer_hashed(uint input){
	uint x = input;
	x ^= x >> 16u;
	x *= 0x7feb352du;
	x &= 0xFFFFFFFFu;
	x ^= x >> 15u;
	x *= 0x846ca68bu;
	x &= 0xFFFFFFFFu;
	x ^= x >> 16u;
	uint hashed_integer_result = x;
	return hashed_integer_result;
}

vec3 grid_line (vec2 xy, float local_scale) {
	//Take fractional parts of X and Y
	float x_fract = fract(xy.x);
	float y_fract = fract(xy.y);
	//Test each part to see if the fractional part is close to zero or almost one.
	float grid_test = step(x_fract, 0.02) + step(0.98, x_fract) + step(y_fract, 0.02) + step(0.98, y_fract) ;
	float lit = min(1.0, grid_test);
	vec3 grid_light = lit * vec3(0.0, 0.5, 0.2);
	return grid_light;
}

vec2 uv_math(vec2 xy, float local_scale){
	vec2 uv = xy;
	uv = uv * 2.0 - 1.0;
	uv = uv * vec2(1.0, -1.0);
	uv = uv * local_scale;
	return uv;
}

vec3 random_local_point(uint grid_id_x, uint grid_id_y, uint grid_id_z){ //Update the declaration
	//uint combined_uint_for_hashing = combined_x_and_y_uint(grid_id_x, grid_id_y); //Discard old combiner
	uint combined_uint_for_hashing = combined_x_and_y_and_z_uint(grid_id_x, grid_id_y, grid_id_z); //Deploy the new combiner
	uint combined_hash_uint = wellons_integer_hashed(combined_uint_for_hashing);
	uint x_uint = combined_hash_uint >> 16u;
	uint y_uint = combined_hash_uint &0xFFFFu;
	float x_normalized_hash = float(x_uint) / float(65536);
	float y_normalized_hash = float(y_uint) / float(65536);
	combined_hash_uint = wellons_integer_hashed(combined_hash_uint); //Hash the hash
	uint z_uint = combined_hash_uint >> 16u; //Extract the left side of the hash to obtain Z.
	float z_normalized_hash = float(z_uint) / float (65536); //Normalize Z by turning it from a gigantic number to something between 0 and 1
	//return vec2(x_normalized_hash, y_normalized_hash); //Discard old return
	return vec3(x_normalized_hash, y_normalized_hash, z_normalized_hash);//Construct vec3 with Z added
}

//vec2 random_local_point(uint grid_id_x, uint grid_id_y){
	//uint combined_uint_for_hashing = combined_x_and_y_uint(grid_id_x, grid_id_y);
	//uint combined_hash_uint = wellons_integer_hashed(combined_uint_for_hashing);
	//uint x_uint = combined_hash_uint >> 16u;
	//uint y_uint = combined_hash_uint &0xFFFFu;
	//float x_normalized_hash = float(x_uint) / float(65536);
	//float y_normalized_hash = float(y_uint) / float(65536);
	//return vec2(x_normalized_hash, y_normalized_hash);
//}

void fragment() {
	float animated_z = z_source;
	//animated_z = animated_z + TIME; //Uncomment this line to turn animation on and off. Coding with an animation active will drive you insane.
	//animated_z += floor(TIME) * 0.05; //A more epilepsy-safe version of testing TIME animations.
	vec2 uv = uv_math(UV, scale); //Converts UV built-in input to useful uv's adjusted for scale/monitor
	vec3 col = vec3(0.); //Declares a color vector3 and zeros it out
	//uv = uv + 0.3 * sin(uv.yx * 2.0 + TIME); //Domain warping example, turn on to try domain warping
	uint uv_grid_id_x = grid_id_x(uv); //Helper finds the *global* X cell number using uv
	uint uv_grid_id_y = grid_id_y(uv); //Helper finds the *global* Y cell number using uv
	uint uv_grid_id_z = uint(int(floor(animated_z)));
	float worley_distances[5] = float[5](MAX_DISTANCE,MAX_DISTANCE,MAX_DISTANCE,MAX_DISTANCE,MAX_DISTANCE);
	//Declare an array of floats, each with a default sentinel value set by MAX_DISTANCE constant
	vec3 local_current_pos = vec3(fract(uv.x),fract(uv.y), fract(animated_z)); //Finds the *local* XYZ coordinate within the current grid cell
	for (int local_z = -1; local_z<=1; local_z++){
		for (int local_y = -1; local_y<=1; local_y++){ //Neighbor-checking loop. Loops through three rows, bottom row first
			for (int local_x = -1; local_x<=1; local_x++){ //Loops through three columns, left column first
				//Remember that the math below is about *test* cells. All twenty-seven cells get tested, including the 
				//one in the center that the present pixel resides in.
				uint cell_uint_x = uint(int(uv_grid_id_x) + local_x); //Get test cell's uint identifiers for x 
				uint cell_uint_y = uint(int(uv_grid_id_y) + local_y); //Get test cell's uint identifiers for y
				uint cell_uint_z = uint(int(uv_grid_id_z) + local_z);
				vec3 random_loc_p = random_local_point(cell_uint_x,cell_uint_y,cell_uint_z); //Pass the neighbor cell's uint identifiers in to get a random local point
				//The rlp helper receives three uints and returns a vec3 for a *local* location, just between 0 and 1 for x, y, and z.
				//The pseudo-random point is consistent for any given cell in the grid, because the hash is consistent.
				random_loc_p.x += float(local_x); //Update the hash's point with the neighborhood address known to the 
				//loop. This is -1, 0, or 1.
				//Because those are integers, you have to cast them as floats first. The updated coordinate is something like "-0.23442", for a cell where you added -1.
				random_loc_p.y += float(local_y); //Same for y.
				random_loc_p.z += float(local_z); //And finally same for z.
				float dist = distance(random_loc_p, local_current_pos); //Find the distance between your current position, expressed
				//in local/neighborhood terms (0.323, 0.889, 0.5) and the tested cell's point, also 
				//expressed in neighborhood/local terms (1.2023, 0.323, -0.614).
				winners_podium(dist, worley_distances); //worley_distances isn't scoped within the loop--the winner's podium
				//function thus reaches outside of the loop to update the array as the loop runs to get the correct values.
				//It's only able to do this because winners_podium declared its parameter as "inout". Without that specific
				//language, it would bug out and you'd never notice. Ooof!
			}
		}
	} //NO CHANGES NEEDED TO THE BELOW PORTIONS TO ADD A THIRD DIMENSION
	float result = f0*worley_distances[0] + f1*worley_distances[1] + f2*worley_distances[2] + f3*worley_distances[3] + f4*worley_distances[4];
	result = abs(result); //Godot absolutely accepts below-zero values for colors, and does weird things with those values. You thus
	//have to do an absolute-value clean-up on data that goes below zero, which happens a lot in shaders. Where you put abs() can vary depending
	//on style/taste/your current state of ennui.
	if (normalized_bool){ //This was a normalization we did to make seeing the effects of random noise generation easier in the interface.
		result = result / (UV.x*normalize_factor);
	}
	result = pow(result, exponent); //Worley noise, like other shading witchcraft, is sometimes only visible
	//when exaggerating the values by raising them with an exponent. Otherwise many of our most valuable effects will be too muted to see.
	col = vec3(result); //Lord help you if you got this far but don't know what this line does.
	
	col = col + grid_line(uv, scale); //Add the grid lines.
	ALBEDO = col; ALPHA = 1.0; //Godot specific. Remember when writing in other languages, you often put the final result in a vec4, where the
	//first three floats are for rgb, and the fourth is for alpha.
}

//void fragment() {
	//vec2 uv = uv_math(UV, scale); //Converts UV built-in input to useful uv's adjusted for scale/monitor
	//vec3 col = vec3(0.); //Declares a color vector3 and zeros it out
	////uv = uv + 0.3 * sin(uv.yx * 2.0 + TIME); //Domain warping example, turn on to try domain warping
	//uint uv_grid_id_x = grid_id_x(uv); //Helper finds the *global* X cell number using uv
	//uint uv_grid_id_y = grid_id_y(uv); //Helper finds the *global* Y cell number using uv
	//float worley_distances[5] = float[5](MAX_DISTANCE,MAX_DISTANCE,MAX_DISTANCE,MAX_DISTANCE,MAX_DISTANCE);
	////Declare an array of floats, each with a default sentinel value set by MAX_DISTANCE constant
	//vec2 local_current_pos = vec2(fract(uv.x),fract(uv.y)); //Finds the *local* XY coordinate within the current grid cell
	//for (int local_y = -1; local_y<=1; local_y++){ //Neighbor-checking loop. Loops through three rows, bottom row first
		//for (int local_x = -1; local_x<=1; local_x++){ //Loops through three columns, left column first
			////Remember that the math below is about *test* cells. All nine cells get tested, including the 
			////one in the center that the present pixel resides in.
			//uint cell_uint_x = uint(int(uv_grid_id_x) + local_x); //Get test cell's uint identifiers for x 
			//uint cell_uint_y = uint(int(uv_grid_id_y) + local_y); //Get test cell's uint identifiers for y
			//vec2 random_loc_p = random_local_point(cell_uint_x,cell_uint_y); //Pass the neighbor cell's uint identifiers in to get a random local point
			////The rlp helper receives two uints and returns a vec2 for a *local* location, just between 0 and 1 for x and y.
			////The pseudo-random point is consistent for any given cell in the grid, because the hash is consistent.
			//random_loc_p.x += float(local_x); //Update the hash's point with the neighborhood address known to the 
			////loop. This is -1, 0, or 1.
			////Because those are integers, you have to cast them as floats first. The updated coordinate is something like "-0.23442", for a cell where you added -1.
			//random_loc_p.y += float(local_y); //Same for y.
			//float dist = distance(random_loc_p, local_current_pos); //Find the distance between your current position, expressed
			////in local/neighborhood terms (0.323, 0.889) and the tested cell's point, also 
			////expressed in neighborhood/local terms (1.2023, 0.323).
			//winners_podium(dist, worley_distances); //worley_distances isn't scoped within the loop--the winner's podium
			////function thus reaches outside of the loop to update the array as the loop runs to get the correct values.
			////It's only able to do this because winners_podium declared its parameter as "inout". Without that specific
			////language, it would bug out and you'd never notice. Ooof!
		//}
	//} //NO CHANGES NEEDED TO THE BELOW PORTIONS TO ADD A THIRD DIMENSION
	//float result = f0*worley_distances[0] + f1*worley_distances[1] + f2*worley_distances[2] + f3*worley_distances[3] + f4*worley_distances[4];
	//result = abs(result); //Godot absolutely accepts below-zero values for colors, and does weird things with those values. You thus
	////have to do an absolute-value clean-up on data that goes below zero, which happens a lot in shaders. Where you put abs() can vary depending
	////on style/taste/your current state of ennui.
	//if (normalized_bool){ //This was a normalization we did to make seeing the effects of random noise generation easier in the interface.
		//result = result / (UV.x*normalize_factor);
	//}
	//result = pow(result, exponent); //Worley noise, like other shading witchcraft, is sometimes only visible
	////when exaggerating the values by raising them with an exponent. Otherwise many of our most valuable effects will be too muted to see.
	//col = vec3(result); //Lord help you if you got this far but don't know what this line does.
	//
	//col = col + grid_line(uv, scale); //Add the grid lines.
	//ALBEDO = col; ALPHA = 1.0; //Godot specific. Remember when writing in other languages, you often put the final result in a vec4, where the
	////first three floats are for rgb, and the fourth is for alpha.
//}
