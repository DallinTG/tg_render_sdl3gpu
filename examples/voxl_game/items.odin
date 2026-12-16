package voxl_game

import "core:time"
import tg"../../../tg_render_sdl3gpu"
import sdl "vendor:sdl3"
import "core:log"
import "core:mem"
import "core:hash"
import "core:c"
import "core:fmt"
import "core:thread"
// import hm "../../handle_map_static_virtual"
import hm "core:container/handle_map"
import an"../../ansi"
import lin"core:math/linalg"
import cl"../../clay-odin"
import st"core:strings"
import steam "../../steamworks"
import reg "../../registry"
import "base:intrinsics"


Item_Reg::reg.Registry(Item_Info,Item_HD)
Item_HD::hm.Handle32 // this is a hd used to qwicly ref an item but this hd can change every restart do not save it to disk it is much faster than a Item_ID
Item_ID::reg.Reg_ID // this is a id used to ref a item for things like saveing it is stable and will never change. it is much slower than a Item_HD

Material_Reg::reg.Registry(Material_Info,Material_HD)
Material_HD::hm.Handle32 // this is a hd used to qwicly ref an item but this hd can change every restart do not save it to disk it is much faster than a Item_ID
Material_ID::reg.Reg_ID // this is a id used to ref a item for things like saveing it is stable and will never change. it is much slower than a Item_HD

Item_Tags :: bit_set[Item_Tag]
Item_Tag::enum{
	// ==========================================
	// 🧊 VOXEL WORLD PHYSICS & INTERACTION
	// ==========================================
	Is_Solid,          // Collides with entities; stands as a full block
	Is_Fluid,          // Flowing liquid physics (water, lava)
	Is_Gas,            // Volatile/floating gases (smoke, steam)
	Is_Transparent,    // Renderer passes light through (glass, ice)
	Is_Opaque,         // Blocks rendering and raycasts completely
	Can_Burn,          // Catches fire and spreads it to neighbors
	Is_Fireproof,      // Immune to fire and explosion damage
	Emits_Light,       // Acts as a static or dynamic voxel light source
	Has_Gravity,       // Falls down if there is no block underneath (sand, gravel)
	Is_Replacable,     // Can be placed directly over (tall grass, flowers, water)
	Is_Climbable,      // Entities can move upward through it (ladders, vines)
	Slippery,          // Lowers friction for physics entities (ice, slime)
	Sticky,            // High friction; slows down or stops entities (honey)
	Bouncy,            // Reflects velocity on collision (trampoline, slime block)
	Is_Fragile,        // Breaks instantly when touched/walked on (lilypads, thin ice)

	// ==========================================
	// 🎒 CLASSIFICATION & INVENTORY MANAGEMENT
	// ==========================================
	Is_Block,          // Item can be placed into the world grid
	Is_Tool,           // Can execute functional actions or increase block damage
	Is_Armor,          // Can be equipped to a player or entity armor slot
	Is_Weapon,         // Primarily designed for combat hitboxes
	Is_Edible,         // Can be consumed directly for stats/buffs
	Is_Drinkable,      // Liquid containers (potions, milk)
	Is_Deployable,     // Spawns an entity instead of placing a block (boats, minecarts)
	Is_Currency,       // Used by trading systems (gold coins, emeralds)
	Is_Quest_Item,     // Locked item; cannot be dropped or deleted by players
	Is_Hidden,         // Excluded from creative menus or recipe finders

	// ==========================================
	// 🛠️ TOOL TYPE ARCHETYPES
	// ==========================================

	// ==========================================
	// ⚔️ COMBAT, WEAPONS & EQUIPMENT
	// ==========================================
	Weapon_Melee,      // Standard close-quarters weapon (swords, daggers)
	Weapon_Ranged,     // Needs projectiles to fire (bows, crossbows)
	Weapon_Magic,      // Consumes mana/energy to fire a projectile or spell
	Armor_Head,        // Helmet slot
	Armor_Chest,       // Chestplate slot
	Armor_Legs,        // Leggings slot
	Armor_Feet,        // Boots slot
	Can_Parry,         // Item can block or deflect incoming physical attacks
	Deals_Fire_Damage,  // Applies status effect "On Fire"
	Deals_Frost_Damage, // Slows targets down
	Deals_Toxic_Damage, // Applies Damage Over Time (DOT) poison effects

	// ==========================================
	// 🍞 CONSUMABLES, FLORA & ALCHEMY
	// ==========================================
	Is_Raw,            // Raw item that can cause illness (raw meat)
	Is_Cooked,         // Processed food; safe and provides higher recovery
	Is_Poisonous,      // Bad to consume; applies negative buffs
	Is_Medicinal,      // Restores health directly
	Is_Ingredient,     // Used solely in crafting recipes (sugar, flour, herbs)
	Is_Seed,           // Can be planted into tilled earth to grow crops
	Is_Spore,          // Grows on dark/damp surfaces (mushrooms)

	// ==========================================
	// ⚙️ LOGIC & REDSTONE / AUTOMATION
	// ==========================================
	Is_Power_Source,   // Outputs logic signals (levers, buttons, redstone torches)
	Is_Conductor,      // Transmits signal logic to neighboring blocks (wires)
	Is_Consumer,       // Uses a logic signal to trigger actions (doors, pistons, lights)
	Is_Container,      // Holds extra dynamic inventory arrays (chests, hoppers)
	Allows_Comparator, // Outputs a signal strength based on internal item count
}
Item_Info::struct{
	reg_id:Item_ID,
	handle:Item_HD,
	
	tags:Item_Tags,
	material_hd:Material_HD,
	name:string,

	light_emission:[3]u8,//rgb 0-31 
	// texture_id:tg.Texture_ID_Types,
	// texture_face_index:u16,

	// model_data:Model_Data,
	model:Block_Model_HD,
	texture_data:Texture_Data,

	tier:		Item_Tier,
	rarity:		Item_Rarity,
	
	is_solid: bool,//used for psicks
	is_occupied:bool,//if false will not render
	is_opaque:bool,////if false will not hide nabers faces basickly it lets it be transperint

	infill_type:Infill_Type,

	hitbox_alinment:Hitbox_Alinment,
	sub_grid:Sub_Grid,
	
	var_hitbox_alinment:Hitbox_Alinment,
	var_sub_grid:Sub_Grid,
	

}

Material_Tags :: bit_set[Material_Tag]
Material_Tag::enum{

	Is_Organic,        // Wood, plants, Stone
	Is_Metal,          // Iron, copper, bronze, adamantine
	Is_Gem,            // Diamonds, rubies, quartz crystals
	Is_Fabric,         // Wool, carpets, banners, clothing

	has_wood_v,
	has_stone_v,

}
Tools::enum{
	Tool_Pickaxe,
	Tool_Axe,
	Tool_Shovel,
	Tool_Hoe,
	Tool_Shears,
	Tool_Hammer,
	Tool_Wrench,
}
Material_Info::struct{
	reg_id:Material_ID,
	handle:Material_HD,

	name:string,
	material_tags:	Material_Tags,

	tex_id:reg.Reg_ID,

	hardness:	f32,
	durability:	i32,
	has_tools:	bit_set[Tools],
	col:		[4]f32,
	tier:		Item_Tier,
	rarity:		Item_Rarity,
}
Item_Tier::enum{
	Non,
	_1,
	_2,
	_3,
	_4,
	_5,
	_6,
}
Item_Rarity::enum{
	Non,
	Common,
	Uncommon,
	Rare,
	Epic,
	Legendary,
	Mythic,
	Devine,
	MOFASNSASD
}


Texture_Data :: struct {
	sides:[MAX_MODEL_TEXTURES]Texture_Set,
}

//index is the starting point in the array of textures for this texture set all of the textures usind in a set are continues
// so for exsammple full_ct has 47 textuers so it index is 100 and set_type == full_ct then that mesn the used textures go frome 100 to 146
// extra_variant_count deturmas how meny sets of texturs there are so if this is 0 than nothing changes but if it is 1 then if there was going to be N now there is going N*2
// variant_Type deturmas how the varent is desided
Texture_Set::struct{
	index:int,
	set_type:Texture_Set_Type,
	variant_type:Variant_Set_Type,
	extra_variant_count:u8,
}
Texture_Set_Type::enum u8{
	single, // defalt single textur			1 texture

	//all of these only should be used on the 6 defalt faces
	full_ct,// full conetected textures		47 textures
	vert_ct,// conected textures but just verticly
	hori_ct,// conected textures but just horisontily
	top_ct,// conected textures but just on the top 	2 texture
	bot_ct,// conected textures but just on the bot		2 texture
}
Variant_Set_Type::enum u8{
	even,	//evenly distributes the varents
	rare,	//every next veryent is less likly to apere 
}


init_all_item_data::proc(){
	// reserve(&g.all_block_models,10000)
	// reserve(&g.all_sub_modles,10000)

	mem.dynamic_arena_init(&g.string_arena_raw)
	g.string_arena=mem.dynamic_arena_allocator(&g.string_arena_raw)


	init_texture_facees()
	init_geometry_facees()
	g.cube_face_geometry =  create_cube_face_geometry()
	g.bot_slab_face_geometry = create_slab_face_geometry()
	g.stair_face_geometry = create_stair_face_geometry()
	g.test_gemotry = import_test_gltf_model()
	reg_materials()
	reg_items()
	
	update_geometry_facees()
	update_texture_facees()
}
init_texture_facees::proc(){
	g.texture_facees = tg.init_indexed_gpu_data(tg.Vert_Face_Texure,"texture_facees_gpu_data",bind_to_vert = false,bind_to_frag = true)
}
init_geometry_facees::proc(){
	g.geometry_facees = tg.init_indexed_gpu_data(Vert_Face_Geometry,"geometry_facees_gpu_data",bind_to_vert = true,bind_to_frag = false)
}

update_texture_facees::proc(){
	tg.update_indexed_gpu_data(&g.texture_facees)
}
update_geometry_facees::proc(){
	tg.update_indexed_gpu_data(&g.geometry_facees)
}


add_texture_face::proc(
	tex_id:reg.Reg_ID,
	tint:[4]f32={1,1,1,1},
	tex_id_2:reg.Reg_ID=tg.BLANK_TEX_ID,
	tint_2:[4]f32={0,0,0,0},
	mask_tex_id:reg.Reg_ID=tg.BLANK_TEX_ID,
	mask_tint_l:[4]f32={0,0,0,0},
	mask_tint_d:[4]f32={0,0,0,0},
)->(set:Texture_Set){
	data:DF_FACE_TYPE

	// data.uv[0] =  {0,0}
	// data.uv[1] =  {0,1}
	// data.uv[2] =  {1,1}
	// data.uv[3] =  {1,0}

	texture:=tg.get_texture_by_id(tex_id)

	data.img_index = cast(u32)texture.groop_index
	data.layer = texture.layer
	data.tint = tint

	texture_2:=tg.get_texture_by_id(tex_id_2)

	data.img_index_2 = cast(u32)texture_2.groop_index
	data.layer_2 = texture_2.layer
	data.tint_2 = tint_2

	mask_texture:=tg.get_texture_by_id(mask_tex_id)
	data.mask_index = cast(u32)mask_texture.groop_index
	data.mask_layer = mask_texture.layer
	data.mask_tint_l = mask_tint_l
	data.mask_tint_d = mask_tint_d

	set.index=tg.add_indexed_gpu_data(&g.texture_facees,data)
	return
}
CT_Texture_Source :: union {
	reg.Reg_ID,
	[47]Ct,
}
get_ct_texture_id :: proc(source:CT_Texture_Source,index:int)->reg.Reg_ID {
	switch value in source {
	case reg.Reg_ID:
		return value
	case [47]Ct:
		return reg.id(value[index])
	}
	return tg.BLANK_TEX_ID
}

add_full_ct_texture_set :: proc(
	tex_id:CT_Texture_Source,
	tint:[4]f32={1,1,1,1},
	tex_id_2:CT_Texture_Source=tg.BLANK_TEX_ID,
	tint_2:[4]f32={0,0,0,0},
	mask_tex_id:CT_Texture_Source=tg.BLANK_TEX_ID,
	mask_tint_l:[4]f32={0,0,0,0},
	mask_tint_d:[4]f32={0,0,0,0},
	// variant_type:Variant_Set_Type=.even,
	// extra_variant_count:u8=0,
)->(set:Texture_Set){

	for i in 0..<47 {
		face:=add_texture_face(
			get_ct_texture_id(tex_id,i),
			tint,
			get_ct_texture_id(tex_id_2,i),
			tint_2,
			get_ct_texture_id(mask_tex_id,i),
			mask_tint_l,
			mask_tint_d,
		)

		if i == 0 {
			set.index = face.index
		}else{
			assert(face.index == set.index+i,"CT textures must be contiguous")
		}
	}

	set.set_type = .full_ct
	// set.variant_type = variant_type
	// set.extra_variant_count = extra_variant_count
	return
}

// resends the data to the gpu
fill_sides_all_1_t::proc(set:Texture_Set) -> (sides:[MAX_MODEL_TEXTURES]Texture_Set){
	sides[cast(int)Model_Sides.pos_x] = set
	sides[cast(int)Model_Sides.neg_x] = set
	sides[cast(int)Model_Sides.pos_y] = set
	sides[cast(int)Model_Sides.neg_y] = set
	sides[cast(int)Model_Sides.pos_z] = set
	sides[cast(int)Model_Sides.neg_z] = set
	return
}

DF_Items::enum{
	air,
	dirt,
	grass,
	stone_slate,
	glow_block,
	glow_block_red,
	glow_block_green,
	glow_block_blue,
	test,
	test_dirt,
	
}
creae_df_items_info::proc()->(df_items_info:[DF_Items]Item_Info){
	i:=&df_items_info
	i[.air] = Item_Info{
		
	}
	dirt_t_id:=add_texture_face(reg.id(Textures.Dirt))
	i[.dirt] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(dirt_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		name = "Dirt",
	}
	grass_t_id:=add_texture_face(reg.id(Textures.Grass_Overlay),{.2,.7,.3,1})
	grass_side_t_id:=add_texture_face(reg.id(Textures.Dirt),{1,1,1,1},reg.id(Textures.Grass_Side_Overlay),{.2,.7,.3,1})
	i[.grass] = Item_Info{
		texture_data = {
			sides = [MAX_MODEL_TEXTURES]Texture_Set{
				grass_side_t_id,
				grass_side_t_id,
				grass_t_id,
				dirt_t_id,
				grass_side_t_id,
				grass_side_t_id,
				{},
				{},
			}
		},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		name = "Grass",
	}
	stone_slate_t_id:=add_texture_face(reg.id(Textures.Stone_Slate),{1,1,1,1})
	i[.stone_slate] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(stone_slate_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		name = "Slate",
	}

	glow_block_t_id:=add_texture_face(reg.id(Textures.Stone_Slate),{1,1,1,1})
	i[.glow_block] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(glow_block_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		light_emission = {31,31,31},
		name = "Glow Block",
	}

	i[.glow_block_red] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(glow_block_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		light_emission = {31,0,0},
		name = "Glow Block Red",
	}

	i[.glow_block_green] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(glow_block_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		light_emission = {0,31,0},
		name = "Glow Block Green",
	}

	i[.glow_block_blue] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(glow_block_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		light_emission = {0,0,31},
		name = "Glow Block Blue",
	}

	textur_sides:=fill_sides_all_1_t(glow_block_t_id)
	textur_sides[1]= dirt_t_id
	i[.glow_block_blue] = Item_Info{
		
		texture_data = {sides = textur_sides},
		model = g.test_gemotry,
		is_occupied = true,
		is_opaque = false,
		is_solid = true,
		light_emission = {31,31,31},
		name = "Test",
	}

	
	dirt_test_t_id:=add_full_ct_texture_set(Dirt_CT)
	i[.dirt] = Item_Info{
		texture_data = {sides = fill_sides_all_1_t(dirt_test_t_id)},
		model = g.cube_face_geometry,
		is_occupied = true,
		is_opaque = true,
		is_solid = true,
		name = "Dirt_test",
	}
	return
}

// sand_hd:Item_HD
DF_FACE_TYPE::tg.Vert_Face_Texure
reg_items::proc(){
	df_items:=creae_df_items_info()
	for item, i in df_items{
		g.df_items[i] = reg.add(&g.item_reg,item,reg.id(i))
		// sand_hd=reg.add(&g.item_reg,sand_info,reg.id(DF_Items.dirt))
	}
	iterator:=hm.iterator_make(&g.material_reg.data)
	for mat,mat_hd in hm.iterate(&iterator){
		if .has_stone_v in mat.material_tags{
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1})
				name:=st.concatenate({mat.name," Stone"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.cube_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = true,
					is_solid = true,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Medium_Brick_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Medium Brick"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.cube_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = true,
					is_solid = true,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Small_Brick_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Small Brick"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.cube_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = true,
					is_solid = true,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Small_Cobblestone_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Cobblestone"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.cube_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = true,
					is_solid = true,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Polished_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Polished"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.cube_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = true,
					is_solid = true,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Large_Square_Tiles_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Large Square Tiles"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.cube_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = true,
					is_solid = true,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Large_Square_Tiles_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Large Square Tiles Slab"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.bot_slab_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = false,
					is_solid = true,
					hitbox_alinment = .snap_to_face,
					sub_grid = .grid_2x2,
					var_hitbox_alinment = .snap_to_cell,
					var_sub_grid = .grid_2x2,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
			{
				texture:=add_texture_face(reg.id(mat.tex_id),{1,1,1,1},mask_tex_id = Textures_Dat[.Large_Square_Tiles_Mask].id,mask_tint_l={.9,.9,1,1},mask_tint_d={1,1,.9,1})
				name:=st.concatenate({mat.name," Large Square Tiles Stair"},g.string_arena)
				item:Item_Info={
					name = name,
					tags = {.Is_Solid,.Is_Opaque,.Is_Block,},
					model = g.stair_face_geometry,
					texture_data = {sides = fill_sides_all_1_t(texture)},
					is_occupied = true,
					is_opaque = false,
					is_solid = true,
					hitbox_alinment = .snap_to_cell,
					sub_grid = .grid_1x1,
					var_hitbox_alinment = .snap_to_cell,
					var_sub_grid = .grid_2x2,
				}
				reg.add(&g.item_reg,item,reg.id([2]string{"DF",name}))
			}
		}
	}
}

DF_Materials::enum{
	slate,
}

DF_STONE_HARDNESS::3
DF_STONE_DURABILITY::3
creae_df_materials_info::proc()->(df_items_info:[DF_Materials]Material_Info){
	i:=&df_items_info


	i[.slate] = Material_Info{
		name =			"Slate",
		material_tags =	{.has_stone_v,.Is_Organic,},
		hardness =		DF_STONE_HARDNESS,
		durability =	DF_STONE_DURABILITY,
		col =			{.063,.063,.263,1},
		tier =			.Non,
		rarity =		.Common,
		tex_id = Textures_Dat[.Stone_Slate].id,
	}
	return
}

reg_materials::proc(){
	df_materials:=creae_df_materials_info()
	for material, i in df_materials{
		g.df_materials[i] = reg.add(&g.material_reg,material,reg.id(i))
	}
}





item_info_list_ui_box::proc(ui_box_handle:tg.UI_Box_Handle){
	ui_box,cl_inst,ok,vis:=tg.start_ui_box(ui_box_handle)
	index:=cast(u32)ui_box_handle.idx
	if !ok {return}

	if !vis {return}
	if cl.UI(cl.ID("item_info_list_ui_box_container",index))(tg.ui_box_dec(ui_box_handle,sizing ={cl.SizingFit({0,cast(f32)cl_inst.wh.x*.8}),cl.SizingFit({0,cast(f32)cl_inst.wh.y*.8})} , do_sizing = true,attachment = {.RightTop,.RightTop})) {

		
		if cl.UI(cl.ID("drag_box_item_info_list_ui_box",index))(
			tg.ui_drag_box_dec(ui_box_handle,s.input_events.mouse_move)
		){
			cl.Text("Item Info List",tg.text_dec(text_size_id = .small))
		}
		tg.inspector_go_back_button(&ui_box.inspector,cast(u32)ui_box_handle.idx)

	
		pading:=tg.get_ui_pading(.small)
		tg.clear_fields(&ui_box.inspector)
		tg.collect_fields(&ui_box.inspector)
		if cl.UI(cl.ID("item_info_list_constrante",index))(tg.defalt_box_dec(clip = {vertical=true,childOffset=cl.GetScrollOffset()},child_alignment = {.Left,.Top} )){
			id:u32
			iterator:=hm.iterator_make(&g.item_reg.data)
			for item,item_hd in hm.iterate(&iterator){
				if cl.UI(cl.ID("item_info_list_constrante_row_spacer_3",cast(u32)item_hd.idx))({layout = {sizing = {cl.SizingFit(),cl.SizingFit()},layoutDirection = .LeftToRight,},}){
					cl.TextDynamic(item.name,tg.text_dec(text_size_id = .small))
					if cl.Hovered(){
						if tg.is_input_event(.ui_l_c){
							g.temp_using_item_hd = item_hd
						}
					}
				}
			}
		// 	for &fild ,fild_index in &ui_box.inspector.fields{
		// 		if cl.UI(cl.ID("inspector_constrante_row",cast(u32)fild_index))({
		// 			layout = {
		// 				sizing = {cl.SizingGrow(),cl.SizingFit()},
		// 				layoutDirection = .LeftToRight,
		// 			},
		// 		}
		// 		){
		// 			if cl.UI(cl.ID("inspector_constrante_row_spacer_1",cast(u32)fild_index))({layout = {sizing = {cl.SizingFit(),cl.SizingFit()},layoutDirection = .LeftToRight,},}){
		// 				cl.TextDynamic(fild.name,tg.text_dec(text_size_id = .small))
		// 			}
		// 			if cl.UI(cl.ID("inspector_constrante_row_spacer_2",cast(u32)fild_index))({layout = {sizing = {cl.SizingGrow(),cl.SizingFit()},layoutDirection = .LeftToRight,},}){
		// 				cl.Text("     ",tg.text_dec())
		// 			}
		// 			if cl.UI(cl.ID("inspector_constrante_row_spacer_3",cast(u32)fild_index))({layout = {sizing = {cl.SizingFit(),cl.SizingFit()},layoutDirection = .LeftToRight,},}){

		// 			}
		// 		}
		// 	}
		}
		item_info_list_ui_box_click(ui_box_handle)
	}
}

// ui_item::proc(item_hd:Item_HD){
// 	item,ok:=reg.get(&g.item_reg,item_hd)
// 	textur:=item.texture_data.sides[.pos_x]
// 	if cl.UI(cl.ID("Player_larg_icon", cast(u32)player.info.l_player_icon_id+index))(tg.defalt_img_box_dec(cast(rawptr)&player.info.l_player_icon_gpu_hd,size = player_icon_size)) {
// 	}

// }

item_info_list_ui_box_click::proc(ui_box_handle:tg.UI_Box_Handle){
	ui_box,ok:=tg.get_ui_box(ui_box_handle)
	if !ok {return}
	if ui_box == nil{return}
	if cl.Hovered(){
		if tg.is_input_event(.ui_l_c,always_consume_d = true){
			ui_box.last_interact = s.time.time
		}
	}
}


cleane_up_registryes::proc(){
	reg.destroy(&g.item_reg)
	reg.destroy(&g.material_reg)
	reg.destroy(&g.block_model_reg)
}
