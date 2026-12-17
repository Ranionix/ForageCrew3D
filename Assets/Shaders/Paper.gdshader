shader_type spatial;

uniform sampler2D paper_texture:repeat_enable;
uniform sampler2D paper_normal: hint_normal, repeat_enable;
uniform sampler2D paper_roughness: hint_default_white, repeat_enable;
uniform sampler2D paper_displacement: repeat_enable;
uniform sampler2D paper_writing: source_color, filter_nearest;

uniform float height_scale = 0.2;
uniform float texture_scale = 2.0;
uniform float paper_infuence = 0.5;

varying vec2 text_pos;

void vertex() {
	text_pos = VERTEX.zx;
	float height =texture(paper_displacement, text_pos * texture_scale).z;
	VERTEX.y = height * height_scale;
}

void fragment() {
	NORMAL_MAP = texture(paper_normal, text_pos * texture_scale).xyz;
	ROUGHNESS = texture(paper_roughness, text_pos * texture_scale).r;
	
	vec4 final_color;
	vec4 writing = texture(paper_writing,UV);
	vec4 paperColor = texture(paper_texture, text_pos * texture_scale);
	
	if(writing.a == 0.0){
		final_color = paperColor;
	}
	else{
		final_color = mix(writing, paperColor, paper_infuence);
	}
	ALBEDO = final_color.xyz;
}

//void light() {
//	// Called for every pixel for every light affecting the material.
//	// Uncomment to replace the default light processing function with this one.
//}
