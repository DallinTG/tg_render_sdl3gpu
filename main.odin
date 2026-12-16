package tg_render

import sdl "vendor:sdl3"
import "core:log"
import "core:mem"
import str"core:strings"
import "core:fmt"
import "core:time"
import "core:math"
import "core:path/filepath"
import "core:encoding/json"
import lin"core:math/linalg"
import "base:runtime"
// import hm "handle_map_static_virtual"
import hm "core:container/handle_map"
import reg "registry"
import steam "steamworks"
import "core:os"

import sc"shader_cross"

import "core:image"
import "core:image/jpeg"
import "core:image/bmp"
import "core:image/png"
import "core:image/tga"

import vk "vendor:vulkan"

USE_TRACKING_ALLOCATOR :: #config(USE_TRACKING_ALLOCATOR, true)

Handle :: hm.Handle32
s:^State
State :: struct{
	app_should_close:bool,

	steam:Steam_Info,
	
	//TODO Temp
	// face_indirect_buffer:^sdl.GPUBuffer,
	// face_indirect_transfer:^sdl.GPUTransferBuffer,
	ind_cmd_buff:Mesh_Handle,


	defalt_context: runtime.Context,
	allocator: runtime.Allocator,
	frame_arena: runtime.Arena,
	frame_allocator: runtime.Allocator,
	tracking_allocator: mem.Tracking_Allocator,
	
	
	// swap_chain_texture_format:	sdl.GPUTextureFormat,
	// depth_texture_format:		sdl.GPUTextureFormat,
	
	textures_reg:reg.Registry(Texture, Texture_HD),
	white_texture_hd:Texture_HD,
	bad_texture_hd:Texture_HD,
	blank_texture_hd:Texture_HD,
	// textures:hm.Dynamic_Handle_Map(Texture, Texture_HD),
	// texture_arr_map:map[u64]Texture_HD,
	texture_arr_groop:[Texture_Arr_Groop]Texture_Arr_Data,
	
	texture_groop: Texture_Groop,
	// shaders:        hm.Handle_Map(Shader, Shader_Handle, 200),
	// windows:        hm.Handle_Map(Window, Window_Handle, 50),
	// meshes:         hm.Handle_Map(Mesh, Mesh_Handle, 1024*10),
	// fonts:          hm.Handle_Map(Font, Font_Handle, 200),
	// clay_instances: hm.Handle_Map(Clay_Instance, Clay_I_Handle, 50),
	shaders:		Shader_Handle_Map,
	windows:		Window_Handle_Map,
	meshes:		 	Meshe_Handle_Map,
	fonts:		 	Font_Handle_Map,
	clay_instances: Clay_Instances_Handle_Map,
	// ui_boxes:		hm.Dynamic_Handle_Map(UI_Box_Data, UI_Box_Handle),
	
	defalt_font:Font_Handle,

	gpu_device: ^sdl.GPUDevice,
	copy_cmd_buf   :^sdl.GPUCommandBuffer,
	// render_cmd_buf :^sdl.GPUCommandBuffer,


	time:Time_Info,
	defalt_networking_instance:^Networking_Instance,
	events:[dynamic]sdl.Event,
	input_events:event_data,
	

	ui: UI_Info,
	is_ui_l_click:proc()->(bool),//TODO This needs to be removed
	is_ui_r_click:proc()->(bool),//TODO This needs to be removed

	g_render_settings:G_Render_Settings,

}
G_Render_Settings::struct{
	swap_chain_texture_format:	sdl.GPUTextureFormat,
	depth_texture_format:		sdl.GPUTextureFormat,

	msaa_samp_count:			Sample_Count,
}
DF_G_RENDER_SETTINGS:G_Render_Settings:{
	msaa_samp_count = ._4
}

Clay_Instances_Handle_Map :: hm.Dynamic_Handle_Map(Clay_Instance, Clay_I_Handle)
Font_Handle_Map           :: hm.Dynamic_Handle_Map(Font, Font_Handle)
Meshe_Handle_Map          :: hm.Dynamic_Handle_Map(Mesh, Mesh_Handle)
Shader_Handle_Map         :: hm.Dynamic_Handle_Map(Shader, Shader_Handle)

Init_Dec ::struct{
	win_name:string,
	win_size:[2]i32,
	msaa_txture_createinfo:sdl.GPUTextureCreateInfo
}
ASSETS_PATH:: "assets/"
SHADER_PATH:: ASSETS_PATH+"shaders/"
TEXTUR_PATH:: ASSETS_PATH+"textures/"
INIT_DEC:Init_Dec:{
	win_name="Defalt win name",
	win_size= {1280,780},
	msaa_txture_createinfo=DEFALT_MSAA_TEXTURE_CREATEINFO
}




Vec2 :: [2]f32
Vec3 :: [3]f32
Vec4 :: [4]f32
Mat3 :: lin.Matrix3f32;
Mat4 :: lin.Matrix4f32;

Vertex_Data :: struct #align(16) {
	pos:Vec4,
	// _1:f32,
	col:Vec4,
	uv: [2]f32,
	// _2:[2]f32,
	img_index:u32,
	layer:u32,
	col_over:[4]f32,
}
Vertex_Data_Step :: struct #align(16) {
    pos: Vec4,
    step: [4]i32,
    col: Vec4,
    uv: [2]f32,
    img_index: u32,
    layer: u32,
    col_over: [4]f32,
}
Vertex_Data_t :: struct #align(16){
	pos:Vec4,
	// _1:f32,
	col:Vec4,
	uv: [2]f32,
	// _2:[2]f32,
	img_index:u32,
	layer:u32,
	col_over:[4]f32,
}

UBO :: struct {
    mvp: matrix[4,4]f32,
    camera_step: [4]i32,
    camera_pos: [4]f32,
    step_size: f32,
    _padding: [3]f32,
    viewport_size: [2]f32,
    _padding_2: [2]f32,
}

// rot:f32=0// FIXME this should not be heare

init_tracking_allocator::proc(tra_allocator:^mem.Tracking_Allocator, allocator:= context.allocator,)->(new_allocator:runtime.Allocator){
	when USE_TRACKING_ALLOCATOR {
		mem.tracking_allocator_init(tra_allocator, allocator)
		new_allocator = mem.tracking_allocator(tra_allocator)
		return new_allocator
	}
	return allocator
}





end_tracking_allocator::proc(tra_allocator:^mem.Tracking_Allocator){
	when USE_TRACKING_ALLOCATOR {
		for _, val in tra_allocator.allocation_map {
			log.errorf("\n%v: Leaked %v bytes,err: %v , mode:%v\n", val.location, val.size,val.err,val.mode)
			if val.size<256 {
				
				str_b:=cast([^]u8)val.memory
				str_d:=str_b[:val.size]
				str:=cast(string)str_d
				fmt.print(str)
			}
		}
		if len(tra_allocator.allocation_map) > 0 {
			log.log(.Error,"found ",len(tra_allocator.allocation_map), "mem leaks")
		}
		mem.tracking_allocator_destroy(tra_allocator)
	}
}

Init_Settings::struct{
	force_vulkin:bool,
	debug_mode:bool,
	suported_shaders:sdl.GPUShaderFormat,
	init_flags: sdl.InitFlags,
}
DF_INIT_SETTINGS:Init_Settings:{
	force_vulkin = false,
	debug_mode = true,
	suported_shaders = {.SPIRV ,.DXIL ,.MSL},
	init_flags = {.VIDEO},
}
DF_VULKIN_ONLY_INIT_SETTINGS:Init_Settings:{
	force_vulkin = true,
	debug_mode = true,
	suported_shaders = {.SPIRV},
	init_flags = {.VIDEO},
}
init :: proc(state:^State=nil,init_settings:Init_Settings=DF_INIT_SETTINGS, allocator:= context.allocator, location:=#caller_location)->(new_state:^State){
	ok:bool
	sdl.SetLogPriorities(.VERBOSE)
	// sdl.SetLogOutputFunction()
	if state != nil{
		s = state
	}else{
		s = new(State)
	}
	new_state = s
	
	s.g_render_settings = DF_G_RENDER_SETTINGS
	s.frame_allocator = runtime.arena_allocator(&s.frame_arena)
	s.allocator = allocator
	ok = sdl.Init(init_settings.init_flags)
	log.log(.Info, "GPU drivers:", sdl.GetNumGPUDrivers())
	for i in 0..<sdl.GetNumGPUDrivers() {
		log.log(.Info,i, sdl.GetGPUDriver(i))
	}
	assert(ok , "SDL init failed")

	if !init_settings.force_vulkin {
		s.gpu_device = sdl.CreateGPUDevice(init_settings.suported_shaders ,init_settings.debug_mode, nil)
		assert(s.gpu_device != nil,"SDL CreateGPUDevice failed gen_gpu")
	}else{
		vulkan_11_features := vk.PhysicalDeviceVulkan11Features{
			sType = .PHYSICAL_DEVICE_VULKAN_1_1_FEATURES,
			pNext = nil,
			shaderDrawParameters = true,
		}
		vulkan_options := sdl.GPUVulkanOptions{
			vulkan_api_version = vk.MAKE_API_VERSION(0, 1, 2, 0),
			feature_list       = rawptr(&vulkan_11_features),
		}

		props := sdl.CreateProperties()

		sdl.SetStringProperty(
			props,
			sdl.PROP_GPU_DEVICE_CREATE_NAME_STRING,
			"vulkan",
		)
		sdl.SetPointerProperty(
			props,
			sdl.PROP_GPU_DEVICE_CREATE_VULKAN_OPTIONS_POINTER,
			rawptr(&vulkan_options),
		)
		sdl.SetBooleanProperty(
			props,
			sdl.PROP_GPU_DEVICE_CREATE_SHADERS_SPIRV_BOOLEAN,
			true,
		)
		sdl.SetBooleanProperty(
			props,
			sdl.PROP_GPU_DEVICE_CREATE_DEBUGMODE_BOOLEAN,
			init_settings.debug_mode,
		)

		log.log(.Info,"GPU hint:", sdl.GetHint("SDL_GPU_DRIVER"))

		s.gpu_device = sdl.CreateGPUDeviceWithProperties(props)

		sdl.DestroyProperties(props)
		
		if s.gpu_device == nil {
			log.log(.Error, "Vulkan device creation failed:", sdl.GetError())
			assert(s.gpu_device != nil,fmt.aprint("SDL CreateGPUDevice failed in VULKIN_ONLY path",sdl.GetError()))
		}
	}
	log.log(.Info, "GPU driver:", sdl.GetGPUDeviceDriver(s.gpu_device))

	init_steam()

	try_depth_format::proc(format: sdl.GPUTextureFormat){
		if sdl.GPUTextureSupportsFormat(s.gpu_device, format, .D2, {.DEPTH_STENCIL_TARGET}){
			s.g_render_settings.depth_texture_format = format
		}
	}
	s.g_render_settings.depth_texture_format = .D16_UNORM
	try_depth_format(.D24_UNORM)
	try_depth_format(.D32_FLOAT)

	s.copy_cmd_buf = sdl.AcquireGPUCommandBuffer(s.gpu_device)
	init_texture_arr_groop()
	s.defalt_font = load_font_from_data(font_id = "font_1",height = 16)
	s.defalt_context = context
	reg_defalt_assets()
	init_all_themes()
	return
}

Window_Handle_Map         :: hm.Dynamic_Handle_Map(Window, Window_Handle)
Window_Handle :: distinct Handle
Window::struct{
	handle:Window_Handle,
	data:^sdl.Window,
	swap_chain_format:sdl.GPUTextureFormat,
	// swap_chain:^sdl.GPUTexture,//TODO move this to Render_Target:
	// msaa_tex:^sdl.GPUTexture,
	Render_Target:Render_Target,
	last_frame_updated:u64,
	// msaa_texture_createinfo : sdl.GPUTextureCreateInfo,
}


init_window::proc(dec:Init_Dec=INIT_DEC)->(window_hd:Window_Handle){
	win_name:=frame_cstring(dec.win_name)
	window_data := sdl.CreateWindow(win_name,dec.win_size.x,dec.win_size.y,{})
	assert(window_data != nil,"SDL CreateWindow failed")
	
	ok:=sdl.ClaimWindowForGPUDevice(s.gpu_device,window_data)
	assert(ok,"SLD ClaimWindowForGPUDevice failed")
	
	// ok = sdl.SetGPUSwapchainParameters(s.gpu_device,window_data,sdl.GPUSwapchainComposition{},sdl.GPUPresentMode{})
	
	win_dec:=dec
	win_dec.msaa_txture_createinfo.sample_count = Sample_Count_To_SDL_Sample_Count[s.g_render_settings.msaa_samp_count]
	window:Window={
		data = window_data,
		swap_chain_format = sdl.GetGPUSwapchainTextureFormat(s.gpu_device, window_data),
		Render_Target = Render_Target{
			msaa_texture_createinfo = win_dec.msaa_txture_createinfo
		}
	}
	s.g_render_settings.swap_chain_texture_format = window.swap_chain_format
	window_hd = hm.add(&s.windows,window)

	swapchane_ok:=sdl.SetGPUSwapchainParameters(s.gpu_device,window.data,.SDR,.IMMEDIATE)
	return
}

start_tick::proc()->(app_should_close:bool){//returns true if app_should_close
	free_all(s.frame_allocator)
	clear(&s.events)
	event:sdl.Event
	// s.input.mouse_move = {}//reset mouse_move
	// s.input.mouse_wheel = {}//reset mouse_wheel

	s.app_should_close = false
	for sdl.PollEvent(&event) {
		append(&s.events,event)
		#partial switch event.type{
		case .QUIT:

			s.app_should_close = true
		case .WINDOW_CLOSE_REQUESTED:
			win := sdl.GetWindowFromID(event.window.windowID)
			if hm.len(s.windows) <= 1 {
				s.app_should_close = true
			}
			remove_window(win)
		}
	}
	return s.app_should_close 
}


R_Pass ::struct{
	window_hd: Window_Handle,
	// render_cmd_buf :^sdl.GPUCommandBuffer,
	frame_data:^Frame_Data,//this points to the spisific data that is globl to the curent frame
	info:Render_Pass_Info,
	render_pas: ^sdl.GPURenderPass,
	pipeline: [Sample_Count][GPU_Pipeline_Vs]^sdl.GPUGraphicsPipeline,
	sampler: ^sdl.GPUSampler,
	
	msaa_texture: ^sdl.GPUTexture,
	
	texture_sampler_binding:[dynamic;100]sdl.GPUTextureSamplerBinding,//this gets rebuilt per frame

	// win_size:[2]i32,
	ubo:UBO,
	render_target:^Render_Target,

	name:string, // used for debuging
}

Render_Pass_Info::struct{
	// load_op : sdl.GPULoadOp, 
	clear_color : [4]f32,
	has_depth_stencil_target:bool,
	// depth_texture_createinfo : sdl.GPUTextureCreateInfo,
	// depth_msaa_texture_createinfo : sdl.GPUTextureCreateInfo,
	// msaa_texture_createinfo : sdl.GPUTextureCreateInfo,
	depth_stencil_state : sdl.GPUDepthStencilState,
	rasterizer_state : sdl.GPURasterizerState,
	blend_state : sdl.GPUColorTargetBlendState,
	vertex_input_state : sdl.GPUVertexInputState,
}

C_Pass :: struct {
	frame_data:^Frame_Data,
	compute_pas:^sdl.GPUComputePass,
	pipeline:^sdl.GPUComputePipeline,

	name:string,
}

GPU_Pipeline_Vs::enum{
	triangle_list,
	line_list,
}
Sample_Count::enum{
	_1,
	_2,
	_4,
	_8,
}

Sample_Count_To_SDL_Sample_Count:[Sample_Count]sdl.GPUSampleCount={
	._1 = ._1,
	._2 = ._2,
	._4 = ._4,
	._8 = ._8,
}


create_render_pass :: proc (
	frame_data:^Frame_Data,
	vert_shader_hd: Shader_Handle, 
	frag_shader_hd: Shader_Handle, 
	info:Render_Pass_Info=DEFALT_MASKED_PASS, 
	name:string="Not Named"
) ->(pass:R_Pass){

	vert_shader:=get_shader(vert_shader_hd)
	frag_shader:=get_shader(frag_shader_hd)

	pass.info = info
	pass.frame_data = frame_data
	pass.name = name // This is just for debuging
	pass.sampler = sdl.CreateGPUSampler(s.gpu_device,sdl.GPUSamplerCreateInfo{
		min_filter = .LINEAR,
		mag_filter = .NEAREST,
		mipmap_mode = .LINEAR,
	
	    address_mode_u = .MIRRORED_REPEAT,
	    address_mode_v = .MIRRORED_REPEAT,
	    address_mode_w = .MIRRORED_REPEAT,
	// mip_lod_bias = -1.0,
		min_lod = 0,
		max_lod = 12,

	    enable_anisotropy = true,
	    max_anisotropy = 8,
		enable_compare = true
	})

	target_info := sdl.GPUGraphicsPipelineTargetInfo{
		num_color_targets = 1,
		color_target_descriptions=&(sdl.GPUColorTargetDescription{
			// format = window.swap_chain_format,
			format = s.g_render_settings.swap_chain_texture_format,
			blend_state = pass.info.blend_state,
		}),
		has_depth_stencil_target = pass.info.has_depth_stencil_target,
		depth_stencil_format = s.g_render_settings.depth_texture_format,
		
	}
	for msa in Sample_Count{
		pass.pipeline[msa][.triangle_list] = sdl.CreateGPUGraphicsPipeline(s.gpu_device,sdl.GPUGraphicsPipelineCreateInfo{
			vertex_shader = vert_shader.shader,
			fragment_shader = frag_shader.shader,
			primitive_type = .TRIANGLELIST,
			// primitive_type = .LINELIST,
			vertex_input_state = pass.info.vertex_input_state,
			depth_stencil_state = pass.info.depth_stencil_state,
			rasterizer_state = pass.info.rasterizer_state,
			target_info = target_info,
			multisample_state = sdl.GPUMultisampleState{
				sample_count= Sample_Count_To_SDL_Sample_Count[msa],
				// enable_alpha_to_coverage = true,
			},
		})
	
		pass.pipeline[msa][.line_list] = sdl.CreateGPUGraphicsPipeline(s.gpu_device,sdl.GPUGraphicsPipelineCreateInfo{
			vertex_shader = vert_shader.shader,
			fragment_shader = frag_shader.shader,
			primitive_type = .TRIANGLELIST,
			// primitive_type = .LINELIST,
			vertex_input_state = pass.info.vertex_input_state,
			depth_stencil_state = pass.info.depth_stencil_state,
			rasterizer_state = pass.info.rasterizer_state,
			target_info = target_info,
			multisample_state = sdl.GPUMultisampleState{
				sample_count=  Sample_Count_To_SDL_Sample_Count[msa],
				// enable_alpha_to_coverage = true,
			},
		})
	}
	// resize_dynamic_array(&pass.texture_sampler_binding,5)
	return pass
}

create_compute_pass :: proc(
	frame_data:^Frame_Data,
	comp_shader_hd: Shader_Handle, 
	name:string="Not Named",
) -> (pass:C_Pass) {

	pass.frame_data = frame_data
	pass.name = name
	comp_shader:=get_shader(comp_shader_hd)

	pass.pipeline = sdl.CreateGPUComputePipeline(s.gpu_device, sdl.GPUComputePipelineCreateInfo{
		code_size = len(comp_shader.data),
		code = raw_data(comp_shader.data),
		entrypoint = "main",
		format = {comp_shader.format},

		num_samplers = 0,
		num_readonly_storage_textures = 0,
		num_readonly_storage_buffers = 2,
		num_readwrite_storage_textures = 0,
		num_readwrite_storage_buffers = 1,
		num_uniform_buffers = 1,

		threadcount_x = 64,
		threadcount_y = 1,
		threadcount_z = 1,
	})

	assert(pass.pipeline != nil, "failed to create compute pipeline")
	return pass
}

Render_Type::enum{
	vertex,
	face,
}

render_pass_setup::proc(
	pass:^R_Pass,
	cam:^Camera,
	pipeline_vs:GPU_Pipeline_Vs = .triangle_list,
	do_revers_z:bool=false,
) ->(ok:bool){
	if pass == nil {
		log.log(.Warning,"\n",pass.name,"pass == nil\n")
		return 
	}
	if pass.render_target == nil{
		if !s.app_should_close{
			log.log(.Warning,"\n",pass.name,"pass.render_target == nil\n")
		}
		return
	}
	// view_mat :Mat4= 1//lin.matrix4_look_at_f32(cam.pos, cam.target, {0,1,0})
	// proj_mat :Mat4= 1//lin.matrix4_perspective_f32(lin.to_radians(cast(f32)90), cast(f32)render_target.wh.x / cast(f32)render_target.wh.y, 0.001, 1000)
	

	mvp:Mat4
	if !do_revers_z{
		mvp=cam.p*cam.v
	}else{
		mvp=cam.r_p*cam.v
	}

	modl_mat := lin.matrix4_translate_f32({0,0,0})//*lin.matrix4_rotate_f32(rot, {0,0,0})
	pass.ubo = {
	    mvp = mvp * modl_mat,
	    camera_step = {cam.w_pos.step.x, cam.w_pos.step.y, cam.w_pos.step.z, 0},
	    camera_pos = {cam.w_pos.pos.x, cam.w_pos.pos.y, cam.w_pos.pos.z, 0},
	    step_size = cam.step_size,
	    viewport_size = cast([2]f32)cam.texture_size,
	}

	sdl.BindGPUGraphicsPipeline(pass.render_pas,pass.pipeline[s.g_render_settings.msaa_samp_count][pipeline_vs])

	sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 0, &pass.ubo,size_of(pass.ubo))
	


	clear(&pass.texture_sampler_binding)
	for &texture in  s.texture_arr_groop{
		if texture != {}{
			texture:=get_gpu_texture(texture.tex_hd)
			append(&pass.texture_sampler_binding ,sdl.GPUTextureSamplerBinding{ texture = texture.data, sampler = pass.sampler})
		}
	}
	sdl.BindGPUFragmentSamplers(pass.render_pas, 0, raw_data(pass.texture_sampler_binding[:]), cast(u32)len(pass.texture_sampler_binding))
	return true
}
do_render_pass::proc(
	pass:^R_Pass,
	cam:^Camera,
	meshes_hd:[]Mesh_Handle,
	indexed_gpu_data:[]^Indexed_GPU_Data,
	indirect_cmds:[]Mesh_Handle,
	type:Render_Type = .vertex,
	pipeline_vs:GPU_Pipeline_Vs = .triangle_list,
	do_revers_z:bool = false,
){
	ok:= render_pass_setup(pass=pass,cam=cam,pipeline_vs=pipeline_vs,do_revers_z=do_revers_z)
	if !ok {return}

	switch type{
	case .vertex:
		for mesh_hd in meshes_hd{
			mesh:=get_mesh(mesh_hd)
			sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &mesh.mesh_mat,size_of(mesh.mesh_mat))
			// sdl.BindGPUVertexStorageBuffers
			sdl.BindGPUVertexStorageBuffers(pass.render_pas, 0, &mesh.gpu.vertex_buf,1)
			sdl.BindGPUVertexStorageBuffers(pass.render_pas, 1, &mesh.gpu.index_buf,1)	
			sdl.DrawGPUPrimitives(pass.render_pas,mesh.gpu.index_count, 1, 0, 0) 
			
		}
	case .face:
		if len(indirect_cmds) >0{
			assert(len(meshes_hd)==len(indirect_cmds), "number od meshes and indirect_cmds must be the same")
			for mesh_hd,i in meshes_hd{
				mesh:=get_mesh(mesh_hd)
				// sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &mesh.mesh_mat,size_of(mesh.mesh_mat))
				// new_mat:Mat4 = 1
				// fmt.print(new_mat,"\n")
				// sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &new_mat,size_of(new_mat))
				vert_buffer_count:u32
				frag_buffer_count:u32

				sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &mesh.gpu.vertex_buf,1)
				// sdl.BindGPUFragmentStorageBuffers(pass.render_pas, frag_buffer_count, &mesh.gpu.vertex_buf,1)
				vert_buffer_count+=1
				// frag_buffer_count+=1
				for data in indexed_gpu_data{
					index_mesh :=get_mesh(data.mesh_hd)
					if data.bind_to_vert{
						sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &index_mesh.gpu.vertex_buf,1)
						vert_buffer_count+=1
					}
					if data.bind_to_frag{
						sdl.BindGPUFragmentStorageBuffers(pass.render_pas, frag_buffer_count, &index_mesh.gpu.vertex_buf,1)
						frag_buffer_count+=1
					}
				}
				cmd:=get_mesh(indirect_cmds[i])
				cmd_count:=cast(u32)(cmd.gpu.index_count)
				sdl.DrawGPUPrimitivesIndirect(
					pass.render_pas,
					cmd.gpu.vertex_buf,
					0,
					cmd_count,
				)
			}
		}else{
			for mesh_hd in meshes_hd{
				mesh:=get_mesh(mesh_hd)
				// sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &mesh.mesh_mat,size_of(mesh.mesh_mat))
				// sdl.BindGPUVertexStorageBuffers

				vert_buffer_count:u32
				frag_buffer_count:u32
				sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &mesh.gpu.vertex_buf,1)
				vert_buffer_count+=1
				for data in indexed_gpu_data{
					index_mesh :=get_mesh(data.mesh_hd)
					if data.bind_to_vert{
						sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &index_mesh.gpu.vertex_buf,1)
						vert_buffer_count+=1
					}
					if data.bind_to_frag{
						sdl.BindGPUFragmentStorageBuffers(pass.render_pas, frag_buffer_count, &index_mesh.gpu.vertex_buf,1)
						frag_buffer_count+=1
					}
				}
				face_count:=cast(u32)(len(mesh.cpu.vertex_buf.buffer.buf)/mesh.cpu.attribute_size)
				sdl.DrawGPUPrimitives(pass.render_pas,mesh.gpu.vertex_count*6, 1, 0, 0) 
			}
		}
	}
}

do_render_pass_vert::proc(
	pass:^R_Pass,
	cam:^Camera,
	meshes_hd:[]Mesh_Handle,
	pipeline_vs:GPU_Pipeline_Vs = .triangle_list,
	do_revers_z:bool = false,
){
	ok:= render_pass_setup(pass=pass,cam=cam,pipeline_vs=pipeline_vs,do_revers_z=do_revers_z)
	if !ok {return}
	for mesh_hd in meshes_hd{
		mesh:=get_mesh(mesh_hd)
		sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &mesh.mesh_mat,size_of(mesh.mesh_mat))
		// sdl.BindGPUVertexStorageBuffers
		sdl.BindGPUVertexStorageBuffers(pass.render_pas, 0, &mesh.gpu.vertex_buf,1)
		sdl.BindGPUVertexStorageBuffers(pass.render_pas, 1, &mesh.gpu.index_buf,1)	
		sdl.DrawGPUPrimitives(pass.render_pas,mesh.gpu.index_count, 1, 0, 0) 
		
	}
}

do_render_pass_face::proc(
	pass:^R_Pass,
	cam:^Camera,
	meshes_hd:[]Mesh_Handle,
	indexed_gpu_data:[]^Indexed_GPU_Data,
	pipeline_vs:GPU_Pipeline_Vs = .triangle_list,
	do_revers_z:bool = false,
){
	ok:= render_pass_setup(pass=pass,cam=cam,pipeline_vs=pipeline_vs,do_revers_z=do_revers_z)
	if !ok {return}


	for mesh_hd in meshes_hd{
		mesh:=get_mesh(mesh_hd)
		// sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &mesh.mesh_mat,size_of(mesh.mesh_mat))
		// sdl.BindGPUVertexStorageBuffers

		vert_buffer_count:u32
		frag_buffer_count:u32
		sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &mesh.gpu.vertex_buf,1)
		vert_buffer_count+=1
		for data in indexed_gpu_data{
			index_mesh :=get_mesh(data.mesh_hd)
			if data.bind_to_vert{
				sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &index_mesh.gpu.vertex_buf,1)
				vert_buffer_count+=1
			}
			if data.bind_to_frag{
				sdl.BindGPUFragmentStorageBuffers(pass.render_pas, frag_buffer_count, &index_mesh.gpu.vertex_buf,1)
				frag_buffer_count+=1
			}
		}
		face_count:=cast(u32)(len(mesh.cpu.vertex_buf.buffer.buf)/mesh.cpu.attribute_size)
		sdl.DrawGPUPrimitives(pass.render_pas,mesh.gpu.vertex_count*6, 1, 0, 0) 
	}
}

do_render_pass_face_inderect::proc(
	pass:^R_Pass,
	cam:^Camera,
	meshes_hd:[]Mesh_Handle,
	indexed_gpu_data:[]^Indexed_GPU_Data,
	indirect_cmds:[]Mesh_Handle,
	cmd_count:u32,
	pipeline_vs:GPU_Pipeline_Vs = .triangle_list,
	do_revers_z:bool = false,
){
	ok:= render_pass_setup(pass=pass,cam=cam,pipeline_vs=pipeline_vs,do_revers_z=do_revers_z)
	if !ok {return}

	assert(len(meshes_hd)==len(indirect_cmds), "number od meshes and indirect_cmds must be the same")
	for mesh_hd,i in meshes_hd{
		mesh:=get_mesh(mesh_hd)
		// sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &mesh.mesh_mat,size_of(mesh.mesh_mat))
		// new_mat:Mat4 = 1
		// fmt.print(new_mat,"\n")
		// sdl.PushGPUVertexUniformData(pass.frame_data.render_cmd_buf, 1, &new_mat,size_of(new_mat))
		vert_buffer_count:u32
		frag_buffer_count:u32

		sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &mesh.gpu.vertex_buf,1)
		// sdl.BindGPUFragmentStorageBuffers(pass.render_pas, frag_buffer_count, &mesh.gpu.vertex_buf,1)
		vert_buffer_count+=1
		// frag_buffer_count+=1
		for data in indexed_gpu_data{
			index_mesh :=get_mesh(data.mesh_hd)
			if data.bind_to_vert{
				sdl.BindGPUVertexStorageBuffers(pass.render_pas, vert_buffer_count, &index_mesh.gpu.vertex_buf,1)
				vert_buffer_count+=1
			}
			if data.bind_to_frag{
				sdl.BindGPUFragmentStorageBuffers(pass.render_pas, frag_buffer_count, &index_mesh.gpu.vertex_buf,1)
				frag_buffer_count+=1
			}
		}
		cmd:=get_mesh(indirect_cmds[i])
	
		sdl.DrawGPUPrimitivesIndirect(
			pass.render_pas,
			cmd.gpu.vertex_buf,
			0,
			cmd_count,
		)
	}

	
}

Frustum_Cull_Params :: struct {
    mvp: Mat4,
    chunk_count: u32,
    do_chunk_back_face_culling: u32,
    _padding: [2]u32,
    cam_chunk_pos: [4]i32,
    camera_pos: [4]f32,
    step_size: f32,
    _padding2: [3]f32,
}

frustum_cull_indirect :: proc(
    pass:^C_Pass,
    chunk_data_buf:[]^sdl.GPUBuffer,
    source_cmd_buf:[]^sdl.GPUBuffer,
    culled_cmd_buf:^sdl.GPUBuffer,
    cam:^Camera,
    chunk_count:u32,
    do_revers_z:bool = false,
) {
    if pass == nil || chunk_count == 0 {return}

    rw_binding := sdl.GPUStorageBufferReadWriteBinding{buffer = culled_cmd_buf, cycle = true}
    start_compute(pass, {rw_binding})
    if pass.compute_pas == nil {return}

    sdl.BindGPUComputeStorageBuffers(pass.compute_pas, 0, raw_data(source_cmd_buf), 1)
    sdl.BindGPUComputeStorageBuffers(pass.compute_pas, 1, raw_data(chunk_data_buf), 1)

    do_chunk_back_face_culling := u32(1)
	

    mvp:=cam.p*cam.v
    if do_revers_z{
    	mvp = cam.r_p*cam.v
    }
    params := Frustum_Cull_Params{
        mvp = mvp,
        chunk_count = chunk_count,
        do_chunk_back_face_culling = do_chunk_back_face_culling,
        cam_chunk_pos = {cam.w_pos.step.x, cam.w_pos.step.y, cam.w_pos.step.z, 0},
        camera_pos = {cam.w_pos.pos.x, cam.w_pos.pos.y, cam.w_pos.pos.z, 0},
        step_size = cam.step_size,
    }

    sdl.PushGPUComputeUniformData(pass.frame_data.render_cmd_buf, 0, &params, size_of(params))

    sdl.DispatchGPUCompute(pass.compute_pas, (chunk_count + 63) / 64, 1, 1)

    submit_compute(pass)
}


check_and_resize_all_frame_buffers::proc(
	cam:^Camera,
	render_target:Render_Targets,
){
	// fmt.print("waffles")
	render_target := get_render_target(render_target)
	if render_target == nil{
		log.log(.Warning, "render_target == nil",)
		return
	}
	// if render_target.data == nil{return}

	rtci:=&render_target.msaa_texture_createinfo
	cdtci:=&cam.depth_texture_createinfo

	if render_target.wh != {cam.texture_size.x, cam.texture_size.y}{// update depth_texture if screane is resized
		ok:=sdl.WaitForGPUIdle(s.gpu_device)
		if ok{
			log.log(.Info,"\nnew cam.depth_texture size",render_target.wh,[2]i32{cam.texture_size.x, cam.texture_size.y},"\n")

			cam.texture_size.x  = render_target.wh.x
			cam.texture_size.y = render_target.wh.y
	
			cam.texture_size = render_target.wh
			sdl.ReleaseGPUTexture(s.gpu_device, cam.depth_texture)
			cdtci.format =  s.g_render_settings.depth_texture_format
			cdtci.width = cast(u32)cam.texture_size.x
			cdtci.height = cast(u32)cam.texture_size.y
			if cam.texture_size.x > 0 && cam.texture_size.y > 0 {
				cam.depth_texture = sdl.CreateGPUTexture(s.gpu_device, createinfo = cdtci^)		
			}else{
				log.error("render_target.wh")
			}
		}
	}
		
	if render_target.wh != {cast(i32)rtci.width,cast(i32)rtci.height}{// update depth_texture if screane is resized
		ok:=sdl.WaitForGPUIdle(s.gpu_device)
		if ok{
			log.log(.Info,"\nnew pass.msaa_texture size",render_target.wh,[2]i32{cast(i32)rtci.width,cast(i32)rtci.height},"\n")

			rtci.width  = cast(u32)render_target.wh.x
			rtci.height = cast(u32)render_target.wh.y
			
			sdl.ReleaseGPUTexture(s.gpu_device, render_target.msaa_tex)
			rtci.format =  s.g_render_settings.swap_chain_texture_format
			rtci.width = cast(u32)render_target.wh.x
			rtci.height = cast(u32)render_target.wh.y
			if render_target.wh.x > 0 && render_target.wh.y > 0 {
				render_target.msaa_tex = sdl.CreateGPUTexture(s.gpu_device, createinfo = rtci^)
			}else{
				log.error("render_target.wh")
			}
		}
	}
	
	if cam.depth_texture == nil{
		ok:=sdl.WaitForGPUIdle(s.gpu_device)
		if ok{
			log.log(.Info,"\nnew cam.depth_texture == nil",render_target.wh,[2]i32{cast(i32)cam.texture_size.x,cast(i32)cam.texture_size.y},"\n")

			cdtci.format =  s.g_render_settings.depth_texture_format
			cdtci.width = cast(u32)cam.texture_size.x
			cdtci.height = cast(u32)cam.texture_size.y
			if cam.texture_size.x > 0 && cam.texture_size.y > 0 {
				cam.depth_texture = sdl.CreateGPUTexture(s.gpu_device, createinfo = cdtci^)
			}else{
				log.error("cam.depth_texture")
			}
		}
	}
	
	if render_target.msaa_tex == nil{
		ok:=sdl.WaitForGPUIdle(s.gpu_device)
		if ok{
			log.log(.Info,"\nnew pass.msaa_texture == nil",render_target.wh,[2]i32{cast(i32)render_target.wh.x,cast(i32)render_target.wh.y},"\n")

			rtci.format =  s.g_render_settings.swap_chain_texture_format
			rtci.width = cast(u32)render_target.wh.x
			rtci.height = cast(u32)render_target.wh.y
			if render_target.wh.x > 0 && render_target.wh.y > 0 {
				render_target.msaa_tex = sdl.CreateGPUTexture(s.gpu_device, createinfo = rtci^)
			}else{
				log.error("render_target.msaa_tex")
			}
		}
	}
	
}
start_render::proc(
	pass:^R_Pass,
	cam:^Camera,
	// meshes_hd:[]Mesh_Handle,
	render_target:Render_Targets,
	load_op:	sdl.GPULoadOp  = .CLEAR,
	d_load_op:	sdl.GPULoadOp  = .CLEAR,
	store_op:   sdl.GPUStoreOp = .STORE,
	d_store_op: sdl.GPUStoreOp = .STORE,
	clear_color:[4]f32={.3,.3,.3,1},
	clear_depth:f32 = 1,
){
	if pass == nil {
		log.log(.Warning,"\n",pass.name,"pass == nil\n")
		return
	}
	if cam == nil {
		log.log(.Warning,"\n",pass.name,"cam == nil\n")
		return
	}
	// pass.render_cmd_buf = sdl.AcquireGPUCommandBuffer(s.gpu_device)
	pass.render_target = get_render_target(render_target)
	if pass.render_target == nil {
		if !s.app_should_close{
			log.log(.Warning,"\n",pass.name,"pass.render_target == nil\n")
		}
		return
	}
	switch rt in render_target {
		case Window_Handle:
			win:=get_window(rt)
			if win.last_frame_updated < pass.frame_data.frame_count{
				win.last_frame_updated = pass.frame_data.frame_count
				update_window(win,pass.frame_data.render_cmd_buf)
			}
		case ^Render_Target:
	}
	check_and_resize_all_frame_buffers(cam,render_target)
	if pass.render_target.data != nil{
		texture:=pass.render_target.msaa_tex
		resolve_texture:^sdl.GPUTexture=nil
		if store_op == .RESOLVE ||store_op == .RESOLVE_AND_STORE {
			texture=pass.render_target.msaa_tex
			resolve_texture=pass.render_target.data
		}
		color_target := sdl.GPUColorTargetInfo{
			texture = texture,
			resolve_texture = resolve_texture,
			load_op = load_op,
			clear_color = cast(sdl.FColor)clear_color,
			store_op = store_op,
		}
		depth_target_info:= sdl.GPUDepthStencilTargetInfo{
			texture = cam.depth_texture,
			load_op = d_load_op,
			clear_depth = clear_depth,
			store_op = .STORE,
		}
		pass.render_pas = sdl.BeginGPURenderPass(pass.frame_data.render_cmd_buf, &color_target, 1, &depth_target_info )
	}
}

submit_render::proc(pass:^R_Pass,){
	if s.app_should_close {return}
	if pass == nil {
		log.log(.Warning,"\n",pass.name,"pass == nil\n")
		return
	}
	if pass.render_target == nil {
		log.log(.Warning,"\n",pass.name,"pass.render_target == nil\n")
		return
	}
	sdl.EndGPURenderPass(pass.render_pas)
	// ok := sdl.SubmitGPUCommandBuffer(pass.render_cmd_buf);	assert(ok, "SDL SubmitGPUCommandBuffer Failed\n")
}

start_compute :: proc(
	pass:^C_Pass,
	rw_bindings:[]sdl.GPUStorageBufferReadWriteBinding,
) {
	if pass == nil {return}
	if pass.frame_data == nil || pass.frame_data.render_cmd_buf == nil {return}
	if pass.pipeline == nil {return}
	if pass.compute_pas != nil {
		log.log(.Warning, pass.name, " compute pass already active")
		return
	}

	pass.compute_pas = sdl.BeginGPUComputePass(
		pass.frame_data.render_cmd_buf,
		nil,
		0,
		raw_data(rw_bindings),
		cast(u32)len(rw_bindings),
	)

	if pass.compute_pas == nil {
		log.log(.Error, pass.name, " failed to begin compute pass")
		return
	}

	sdl.BindGPUComputePipeline(pass.compute_pas, pass.pipeline)
}
submit_compute :: proc(pass:^C_Pass) {
	if pass == nil || pass.compute_pas == nil {return}

	sdl.EndGPUComputePass(pass.compute_pas)
	pass.compute_pas = nil
}

Frame_Data::struct{
	render_cmd_buf :^sdl.GPUCommandBuffer,
	frame_count:u64,
}

// this starts the frame 
start_frame::proc(frame:^Frame_Data){
	frame.frame_count+=1
	frame.render_cmd_buf = sdl.AcquireGPUCommandBuffer(s.gpu_device)
}
submit_frame::proc(frame:^Frame_Data){
	if s.app_should_close {return}
	ok := sdl.SubmitGPUCommandBuffer(frame.render_cmd_buf);	assert(ok, "SDL SubmitGPUCommandBuffer Failed\n")
}


update_windows::proc(render_cmd_buf :^sdl.GPUCommandBuffer,){
	my_iter := hm.iterator_make(&s.windows)
	for win, hd in hm.iterate(&my_iter) {
		update_window(win,render_cmd_buf)
	}
}
update_window::proc(win:^Window,render_cmd_buf :^sdl.GPUCommandBuffer,){			swap_chan_w:u32
	swap_chan_h:u32
	if s.app_should_close {return}
	if win == nil{
		log.log(.Warning, "\nwin == nil")
		return
	}
	if !hm.is_valid(&s.windows ,win.handle){
		log.log(.Warning, "\ncan not update window. windowHD is not valid ")
		return
	}
	
	ok:=sdl.WaitAndAcquireGPUSwapchainTexture(render_cmd_buf, win.data, &win.Render_Target.data,&swap_chan_w,&swap_chan_h)
	if !ok {
		log.log(.Debug,"WaitAndAcquireGPUSwapchainTexture failed")
	}
	if win.Render_Target.wh != {cast(i32)swap_chan_w,cast(i32)swap_chan_h}{
		ok:=sdl.WaitForGPUIdle(s.gpu_device)
		if !ok{
			log.log(.Debug,"sdl.WaitForGPUIdle() failed")
		}
	}
	win.Render_Target.wh = {cast(i32)swap_chan_w,cast(i32)swap_chan_h}
	if !ok{log.log(.Debug,"WaitAndAcquireGPUSwapchainTexture failed")}
}
remove_window::proc(win:^sdl.Window){
	win_id := sdl.GetWindowID(win)
	windows_iter := hm.iterator_make(&s.windows)
	for window,hd in hm.iterate(&windows_iter) {
		if sdl.GetWindowID(window.data) == win_id{
			hm.remove(&s.windows,window.handle)
			sdl.DestroyWindow(win)
		}
	}
}

remove_closed_windows::proc(){
	windows_iter := hm.iterator_make(&s.windows)
	for window,hd in hm.iterate(&windows_iter) {
		if sdl.GetWindowID(window.data) == 0 {
			hm.remove(&s.windows,window.handle)
		}
	}
}

get_window::proc(window_hd:Window_Handle) -> (window:^Window){
	window = hm.get(&s.windows,window_hd)
	return window
}
get_window_size::proc(window_hd:Window_Handle)-> (win_size:[2]i32) {
	win:=get_window(window_hd)
	// ok:=sdl.GetWindowSize(win.data,&win_size.x,&win_size.y)
	ok:=sdl.GetWindowSizeInPixels(win.data,&win_size.x,&win_size.y)
	return win_size
}

//cam___________________________________________________________________________
Camera_Types::enum{
	perspective, 
	orthographic,
}

Camera :: struct {
	w_pos: World_Pos,// Camera position relative to its current step. for small worlds this is all you need
	target: [3]f32,


	step_size: f32,//World-space distance represented by one step. 

	zoom: f32,
	look: Look_Dir,
	v:Mat4,
	p:Mat4,
	r_p:Mat4,
	// mvp: Mat4,
	texture_size: [2]i32,
	type: Camera_Types,
	depth_texture_createinfo: sdl.GPUTextureCreateInfo,
	depth_texture: ^sdl.GPUTexture,
}

// a very acurit pos to reduse persition errors
World_Pos :: struct {
	step: [3]i32,// Integer position of that step. used when in a masive world and you start runing into persition errrors
	pos: [3]f32, //Camera position relative to its current step. for small worlds this is all you need
}

Look_Dir::struct{
	yaw: f32,
	pitch: f32,
}

create_camera::proc(
	type:Camera_Types = .perspective,
	depth_texture_createinfo:sdl.GPUTextureCreateInfo = DEFALT_DEPTH_TEXTURE_CREATEINFO,
)->(cam:Camera){
	dec:=depth_texture_createinfo
	dec.sample_count = Sample_Count_To_SDL_Sample_Count[s.g_render_settings.msaa_samp_count]
	cam = {
		type = type,
		zoom = 1,
		depth_texture_createinfo = dec,
	}
	return
}
delete_camera::proc(cam:^Camera){
	if cam.depth_texture != nil{
		sdl.ReleaseGPUTexture(s.gpu_device,cam.depth_texture)
	}
}
screane_space_to_world_2d_f32 :: proc(cam:^Camera, pos:[2]f32) -> (world:[2]f32) {
    world = get_cam_pos_f32(cam).xy + pos * cam.zoom
    return
}



screane_space_to_world_2d :: proc(cam:^Camera, pos:[2]f32) -> (world:World_Pos) {
    delta := [3]f64{f64(pos.x * cam.zoom),f64(pos.y * cam.zoom),0,}
    return world_pos_add(cam.w_pos, delta, cam.step_size)
}

update_camera::proc(cam:^Camera, n_plane:f32=.1 ,f_plane:f32=50000,){
	cam.v,cam.p,cam.r_p=make_view_mat_proj_mat(cam, n_plane, f_plane)
}

normalize_camera_step :: proc(cam: ^Camera) {
    if cam.step_size <= 0 {return}

    for axis in 0..<3 {
        delta := i32(math.floor(cam.w_pos.pos[axis] / cam.step_size))
        cam.w_pos.step[axis] += delta
        cam.w_pos.pos[axis] -= f32(delta) * cam.step_size
    }
}

// this is a very rudimenty controler and should only be used for testing
update_camera_3d :: proc(cam:^Camera, dt:f32=1, sensitivity:f32=.25, speed:f32=.5) {
    move_input:Vec2
    speed:=speed

    if is_input_event(.move_u, always_consume_p = false, always_consume_d = false) do move_input.y = 1
    else if is_input_event(.move_d, always_consume_p = false, always_consume_d = false) do move_input.y = -1

    if is_input_event(.move_l, always_consume_p = false, always_consume_d = false) do move_input.x = -1
    else if is_input_event(.move_r, always_consume_p = false, always_consume_d = false) do move_input.x = 1

    if is_input_event(.ui_shift, always_consume_p = false, always_consume_d = false) {
        speed *= 80
    }

    look_input := s.input_events.mouse_move * sensitivity * dt

    cam.look.yaw = math.wrap(cam.look.yaw - look_input.x, 360)
    cam.look.pitch = math.clamp(cam.look.pitch - look_input.y, -89, 89)

    look_mat := lin.matrix3_from_yaw_pitch_roll_f32(
        lin.to_radians(cam.look.yaw),
        lin.to_radians(cam.look.pitch),
        0,
    )

    forward := look_mat * Vec3{0, 0, -1}
    right := look_mat * Vec3{1, 0, 0}

    move_dir := forward * move_input.y + right * move_input.x
    motion := lin.normalize0(move_dir) * speed * dt

    camera_add_pos_f32(cam, motion)
}

make_view_mat_proj_mat :: proc(cam:^Camera, n_plane:f32,f_plane:f32,) -> (view_mat:Mat4, proj_mat:Mat4, rv_proj_mat:Mat4) {
    switch cam.type {
    case .perspective:
        forward := camera_get_forward(cam)

        view_mat = lin.matrix4_look_at_f32(
            {0, 0, 0},
            forward,
            {0, 1, 0},
        )

        proj_mat = matrix4_perspective_f32(
            lin.to_radians(cast(f32)90 * cam.zoom),
            cast(f32)cam.texture_size.x / cast(f32)cam.texture_size.y,
            n_plane,
            f_plane,
        )
        rv_proj_mat = matrix4_perspective_f32(
            lin.to_radians(cast(f32)90 * cam.zoom),
            cast(f32)cam.texture_size.x / cast(f32)cam.texture_size.y,
            f_plane,
            n_plane,
        )

    case .orthographic:
        view_mat = 1

        proj_mat = lin.matrix_ortho3d_f32(
            left = 0,
            right = cast(f32)cam.texture_size.x * cam.zoom,
            bottom = -cast(f32)cam.texture_size.y * cam.zoom,
            top = 0,
            near = n_plane,
            far = f_plane,
        )
        rv_proj_mat = lin.matrix_ortho3d_f32(
            left = 0,
            right = cast(f32)cam.texture_size.x * cam.zoom,
            bottom = -cast(f32)cam.texture_size.y * cam.zoom,
            top = 0,
            near = f_plane,
            far =  n_plane,
        )
    }

    return
}

matrix4_perspective_f32 :: proc "contextless" (fovy, aspect, near, far: f32, flip_z_axis := true) -> (m: lin.Matrix4f32) #no_bounds_check {
	tan_half_fovy := math.tan(0.5 * fovy)

	m[0, 0] = 1 / (aspect*tan_half_fovy)
	m[1, 1] = 1 / tan_half_fovy

	if flip_z_axis {
		m[2, 2] = -far / (far - near)
		m[3, 2] = -1
	} else {
		m[2, 2] = far / (far - near)
		m[3, 2] = 1
	}

	m[2, 3] = -(far * near) / (far - near)

	return
}

camera_get_forward :: proc(cam:^Camera) -> (forward:Vec3) {
    look_mat := lin.matrix3_from_yaw_pitch_roll_f32(
        lin.to_radians(cam.look.yaw),
        lin.to_radians(cam.look.pitch),
        0,
    )

    forward = look_mat * Vec3{0, 0, -1}
    return
}


// this is a very rudimenty controler and should only be used for testing
update_camera_2d_wasd::proc(cam:^Camera, dt:f32, speed:f32=1.5,){
	// move_input:Vec3
	// if s.input.key_down[.W] do move_input.y = -1
	// else if s.input.key_down[.S] do move_input.y = 1
	// if s.input.key_down[.A] do move_input.x = 1
	// else if s.input.key_down[.D] do move_input.x = -1
	// look_mat := lin.matrix3_from_yaw_pitch_roll_f32(lin.to_radians(cam.look.yaw), lin.to_radians(cam.look.pitch), 0)
	// motion := move_input * speed * dt
	// cam.pos += motion
}

update_camera_zoom::proc(cam:^Camera, speed:f32=1, min_zoom:f32= .1,max_zoom:f32=5){
	// cam.zoom += cast(f32)(s.input.mouse_wheel.integer_y)*.100 * speed
	// if cam.zoom < min_zoom {
	// 	cam.zoom = min_zoom
	// }
	// if cam.zoom > max_zoom{
	// 	cam.zoom = max_zoom
	// }
}

update_camera_2d_pan::proc(cam:^Camera, dt:f32=1, speed:f32=1,){
	// move_input:Vec3
	// if s.input.mouse_button_down[.RIGHT]{
	// 	move_input.x = s.input.mouse_move.x
	// 	move_input.y = s.input.mouse_move.y * -1
	// 	look_mat := lin.matrix3_from_yaw_pitch_roll_f32(lin.to_radians(cam.look.yaw), lin.to_radians(cam.look.pitch), 0)
	// 	motion := move_input * (speed*cam.zoom) * dt
	// 	cam.pos += motion
	// }
}


get_cam_pos_f64 :: proc(cam:^Camera) -> (result: [3]f64) {
	return world_pos_to_f64(cam.w_pos, cam.step_size)
}
world_pos_to_f64 :: proc(pos: World_Pos, step_size: f32) -> (result: [3]f64) {
    if step_size <= 0 do return cast([3]f64)pos.pos

    for axis in 0..<3 {
        result[axis] = f64(pos.step[axis]) * f64(step_size) + f64(pos.pos[axis])
    }
    return
}

get_cam_pos_f32 :: proc(cam:^Camera) -> (result: [3]f32) {
	return world_pos_to_f32(cam.w_pos, cam.step_size)
}
world_pos_to_f32 :: proc(pos: World_Pos, step_size: f32) -> (result: [3]f32) {
        if step_size <= 0 do return pos.pos

    for axis in 0..<3 {
        result[axis] = cast(f32)pos.step[axis] * step_size + pos.pos[axis]
    }
    return
}

world_pos_from_f64 :: proc(pos: [3]f64, step_size: f32) -> (result: World_Pos) {
    if step_size <= 0 {
        result.pos = cast([3]f32)pos
        return
    }

    size := f64(step_size)
    for axis in 0..<3 {
        step := i32(math.floor(pos[axis] / size))
        result.step[axis] = step
        result.pos[axis] = cast(f32)(pos[axis] - f64(step) * size)
    }
    return
}

world_pos_from_f32 :: proc(pos: [3]f32, step_size: f32) -> (result: World_Pos) {
    return world_pos_from_f64(cast([3]f64)pos, step_size)
}

world_pos_add :: proc(pos: World_Pos, delta: [3]f64, step_size: f32) -> (result: World_Pos) {
    result = pos

    if step_size <= 0 {
        result.pos += cast([3]f32)delta
        result.step = {}
        return
    }

    size := f64(step_size)

    for axis in 0..<3 {
        local := f64(result.pos[axis]) + delta[axis]
        step_delta := i32(math.floor(local / size))

        result.step[axis] += step_delta
        result.pos[axis] = cast(f32)(local - f64(step_delta) * size)

        if result.pos[axis] >= step_size {
            result.step[axis] += 1
            result.pos[axis] -= step_size
        }
    }

    return
}

camera_add_pos_f32 :: proc(cam: ^Camera, delta: [3]f32) {
    camera_add_pos(cam, cast([3]f64)delta)
}

camera_add_pos :: proc(cam: ^Camera, delta: [3]f64) {
    cam.w_pos = world_pos_add(cam.w_pos, delta, cam.step_size)
}




camera_set_pos_f64 :: proc(cam: ^Camera, pos: [3]f64) {
    cam.w_pos = world_pos_from_f64(pos, cam.step_size)
}

camera_set_pos_f32 :: proc(cam: ^Camera, pos: [3]f32) {
    cam.w_pos = world_pos_from_f32(pos, cam.step_size)
}


//------------------------------------------------------------------------------
Render_Target::struct{
	data:^sdl.GPUTexture,
	msaa_tex:^sdl.GPUTexture,
	msaa_texture_createinfo : sdl.GPUTextureCreateInfo,
	wh:[2]i32,
}
Render_Targets::union{
	Window_Handle,
	^Render_Target,
}
get_render_target::proc(render_target:Render_Targets)->(texture:^Render_Target){
	
	switch rt in render_target {
	case Window_Handle:
		win:=get_window(rt)
		if win != nil{
			texture = &win.Render_Target
			// texture.data = win.swap_chain
			// sdl.GetWindowSize(win.data,&texture.wh.x,&texture.wh.y)
			// sdl.GetWindowSizeInPixels(win.data,&texture.wh.x,&texture.wh.y)
		}
	case ^Render_Target:
		texture = rt
	}
	return texture
}

//------------------------------------------------------------------------------
//call befor closing app dus not close app
cleane_up_app::proc(){
	cleane_up_steam()
	delete(s.events)
	// delete(s.texture_arr_map)
	reg.destroy(&s.textures_reg)
	hm.dynamic_destroy(&s.meshes)
	hm.dynamic_destroy(&s.texture_groop)
	hm.dynamic_destroy(&s.windows)
	hm.dynamic_destroy(&s.shaders)
	hm.dynamic_destroy(&s.clay_instances)
	hm.dynamic_destroy(&s.fonts)
	hm.dynamic_destroy(&s.ui.boxes)
	delete_all_themes()
	free(s)
}




Time_Info::struct{
	start_time:time.Time, // time when game was started
	
	prev_frame_time:time.Time,
	frame_time:f64,//time in seconds sence last frame

	prev_tick_time:time.Time,
	tick_time:f64, //seconds sence last tick

	time:f64, //seconds from game start

	fps:   f64,
	tps:   f64,
	smooth_fps:f64,
	smooth_tps:f64,

	is_120_hz:bool,
	ti_120_hz:f64,
	dt_120_hz:f64,

	is_90_hz:bool,
	ti_90_hz:f64,
	dt_90_hz:f64,

	is_80_hz:bool,
	ti_80_hz:f64,
	dt_80_hz:f64,

	is_60_hz:bool,
	ti_60_hz:f64,
	dt_60_hz:f64,

	is_30_hz:bool,
	ti_30_hz:f64,
	dt_30_hz:f64,

	is_20_hz:bool,
	ti_20_hz:f64,
	dt_20_hz:f64,

	is_15_hz:bool,
	ti_15_hz:f64,
	dt_15_hz:f64,

	is_10_hz:bool,
	ti_10_hz:f64,
	dt_10_hz:f64,

	temp:int,
}

update_time_fps_info::proc(){	
	now := time.now()
	s.time.temp+=1
	if s.time.prev_frame_time != {} {
		since := time.diff(s.time.prev_frame_time, now)
		s.time.frame_time = time.duration_seconds(since)
	}else{
		s.time.frame_time = 100
	}
	s.time.prev_frame_time = now
	if s.time.start_time == {} {
		s.time.start_time = time.now()
	}
	s.time.time = time.duration_seconds(time.since(s.time.start_time))
	s.time.fps = 1/s.time.frame_time
	s.time.smooth_fps=math.lerp(s.time.smooth_fps,s.time.fps, 0.05)
}
update_time_info::proc(){



	now := time.now()
	if s.time.prev_tick_time != {} {
		since := time.diff(s.time.prev_tick_time, now)
		s.time.tick_time = time.duration_seconds(since)
	}else{
		s.time.tick_time = 100
	}
	s.time.prev_tick_time = now
	if s.time.start_time == {} {
		s.time.start_time = time.now()
	}
	s.time.tps = 1/s.time.tick_time
	s.time.time = time.duration_seconds(time.since(s.time.start_time))

	s.time.smooth_tps=math.lerp(s.time.smooth_tps,s.time.tps, 0.01)
	s.time.is_120_hz = false
	s.time.ti_120_hz += s.time.tick_time
	if 1/s.time.ti_120_hz <=120{
		s.time.is_120_hz = true
		s.time.ti_120_hz = 0
	}

	s.time.is_90_hz = false
	s.time.ti_90_hz += s.time.tick_time
	if 1/s.time.ti_90_hz <=90{
		s.time.is_90_hz = true
		s.time.ti_90_hz = 0
	}

	s.time.is_80_hz = false
	s.time.ti_80_hz += s.time.tick_time
	if 1/s.time.ti_80_hz <=80{
		s.time.is_80_hz = true
		s.time.ti_80_hz = 0
	}

	s.time.is_60_hz = false
	s.time.ti_60_hz += s.time.tick_time
	if 1/s.time.ti_60_hz <=60{
		s.time.is_60_hz = true
		s.time.dt_60_hz = s.time.ti_60_hz
		s.time.ti_60_hz = 0
	}

	s.time.is_30_hz = false
	s.time.ti_30_hz += s.time.tick_time
	if 1/s.time.ti_30_hz <=30{
		s.time.is_30_hz = true
		s.time.ti_30_hz = 0
	}

	s.time.is_20_hz = false
	s.time.ti_20_hz += s.time.tick_time
	if 1/s.time.ti_20_hz <=20{
		s.time.is_20_hz = true
		s.time.ti_20_hz = 0
	}

	s.time.is_15_hz = false
	s.time.ti_15_hz += s.time.tick_time
	if 1/s.time.ti_15_hz <=15{
		s.time.is_15_hz = true
		s.time.ti_15_hz = 0
	}

	s.time.is_10_hz = false
	s.time.ti_10_hz += s.time.tick_time
	if 1/s.time.ti_10_hz <=10{
		s.time.is_10_hz = true
		s.time.ti_10_hz = 0
	}
}
