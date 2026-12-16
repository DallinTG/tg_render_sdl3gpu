#+build !freestanding, wasm32, wasm64p32
package groop_allocator

import "base:runtime"
import "core:sync"
import "core:mem"
import "core:fmt"


/*
Allocation entry for the groop allocator.

This structure stores the data related to an allocation.
*/
Groop_Allocator_Entry :: struct {
	// Pointer to an allocated region.
	memory: rawptr,
	// Size of the allocated memory region.
	size: int,
	// Requested alignment.
	alignment: int,
	// Mode of the operation.
	mode: mem.Allocator_Mode,
	// Error.
	err: mem.Allocator_Error,
	// Location of the allocation.
	location:  runtime.Source_Code_Location,
}


/*
Callback type for when groop allocator runs into a bad free.
*/
Groop_Allocator_Bad_Free_Callback :: proc(t: ^Groop_Allocator, memory: rawptr, location: runtime.Source_Code_Location)

/*
Groop allocator data.
*/
Groop_Allocator :: struct {
	backing: mem.Allocator,
	allocation_map: map[rawptr]Groop_Allocator_Entry,
	bad_free_callback: Groop_Allocator_Bad_Free_Callback,
	mutex: sync.Mutex,
	groop:[dynamic]Allocator_Info,
	// suports_free_all:bool,
	backing_features: mem.Allocator_Mode_Set,
}

Allocator_Info ::struct{
	backing: mem.Allocator,
	// suports_free_all:bool,
	backing_features: mem.Allocator_Mode_Set,
}
@(no_sanitize_address)
add_allocator_to_groop::proc(g: ^Groop_Allocator, allocator: mem.Allocator,){
	sync.mutex_guard(&g.mutex)
	new_allocator:Allocator_Info
	new_allocator.backing = allocator
	new_allocator.backing_features = mem.query_features(allocator)
	append(&g.groop,new_allocator)
}
/*
Initialize the groop allocator.

This procedure initializes the groop allocator `g` with a backing allocator
specified with `backing_allocator`. The `internals_allocator` will used to
allocate the tracked data.
*/
@(no_sanitize_address)
groop_allocator_init :: proc(g: ^Groop_Allocator, backing_allocator: mem.Allocator, internals_allocator := context.allocator) {
	g.backing = backing_allocator
	g.allocation_map.allocator = internals_allocator
	g.groop.allocator = internals_allocator
	g.bad_free_callback = groop_allocator_bad_free_callback_panic
	g.backing_features = mem.query_features(backing_allocator)
}


//Destroy the tracking allocator. dus not no a free all
@(no_sanitize_address)
groop_allocator_destroy :: proc(g: ^Groop_Allocator) {
	delete(g.allocation_map)
	delete(g.groop)
	g.allocation_map = {}
} 

//Destroy the tracking allocator. allso calls free all
@(no_sanitize_address)
groop_allocator_destroy_and_free_all :: proc(g: ^Groop_Allocator) {
	free_all(groop_allocator(g))
	groop_allocator_destroy(g)
} 

/*
Default behavior for a bad free: Crash with error message that says where the
bad free happened.
*/
@(no_sanitize_address)
groop_allocator_bad_free_callback_panic :: proc(t: ^Groop_Allocator, memory: rawptr, location: runtime.Source_Code_Location) {
	buf: [256]byte
	offset := 0
	_ = runtime.write_string(&offset, buf[:], "Groop allocator error: Bad free of pointer ")
	_ = runtime.write_u64(&offset, buf[:], u64(uintptr(memory)))
	panic(string(buf[:offset]), loc = location)
}


/*
Groop allocator.

Example:

	package foo

	import "core:mem"
	import "core:fmt"

	main :: proc() {
		track: mem.Groop_Allocator
		mem.groop_allocator_init(&track, context.allocator)
		defer mem.groopg_allocator_destroy(&track)
		context.allocator = mem.groop_allocator(&track)

		do_stuff()

		for _, leak in track.allocation_map {
			fmt.printf("%v leaked %m\n", leak.location, leak.size)
		}
	}
*/
@(require_results, no_sanitize_address)
groop_allocator :: proc(data: ^Groop_Allocator) -> mem.Allocator {
	return mem.Allocator{
		data = data,
		procedure = groop_allocator_proc,
	}
}

@(no_sanitize_address)
groop_allocator_proc :: proc(
	allocator_data: rawptr,
	mode: mem.Allocator_Mode,
	size, alignment: int,
	old_memory: rawptr,
	old_size: int,
	loc := #caller_location,
) -> (result: []byte, err: mem.Allocator_Error) {
	data := (^Groop_Allocator)(allocator_data)
	sync.mutex_guard(&data.mutex)

	if mode == .Query_Info {
	    info := (^mem.Allocator_Query_Info)(old_memory)
	    if info != nil && info.pointer != nil {
	        info.size = nil
	        info.alignment = nil
	        if entry, ok := data.allocation_map[info.pointer]; ok {
	            info.size = entry.size
	            info.alignment = entry.alignment
	        }
	    }
	    return
	}

	


	// if mode == .Free && old_memory != nil && old_memory not_in data.allocation_map {
	// 	if data.bad_free_callback != nil {
	// 		data.bad_free_callback(data, old_memory, loc)
	// 	}
	// } else if mode != .Free_All || .Free_All in data.backing_features {
	//     result, err = data.backing.procedure(data.backing.data, mode, size, alignment, old_memory, old_size, loc)
	//     if err != .None {
	// 		if .Free_All not_in data.backing_features {
	// 	        return
	// 		}else{
	// 		}
	//     }
	// }

	if mode == .Free && old_memory != nil && old_memory not_in data.allocation_map {
		if data.bad_free_callback != nil {
			data.bad_free_callback(data, old_memory, loc)
		}
	} else if mode != .Free_All || .Free_All in data.backing_features {
	    result, err = data.backing.procedure(data.backing.data, mode, size, alignment, old_memory, old_size, loc)
	    if err != .None {
			if .Free_All not_in data.backing_features {
		        return
			}else{
			}
	    }
	}

	result_ptr := raw_data(result)
	
	if data.allocation_map.allocator.procedure == nil {
		data.allocation_map.allocator = context.allocator
	}

	switch mode {
	case .Alloc, .Alloc_Non_Zeroed:
		data.allocation_map[result_ptr] = Groop_Allocator_Entry{
			memory = result_ptr,
			size = size,
			mode = mode,
			alignment = alignment,
			err = err,
			location = loc,
		}
	case .Free:
		delete_key(&data.allocation_map, old_memory)
	case .Free_All:

	    if .Free_All in data.backing_features {

	        // if .Free not_in data.backing_features {
	        //     return nil, .Mode_Not_Implemented
	        // }

	        for ptr, entry in data.allocation_map {

	            _, free_err := data.backing.procedure(data.backing.data, .Free, 0, 0, ptr, entry.size, loc)
	            if free_err != .None {
	                return nil, free_err
	            }
	        }
	    }
	
	    for allocator in data.groop {
	        if .Free_All in allocator.backing_features {
	            err = free_all(allocator.backing)
	            if err != .None {
	                return
	            }
	        }
	    }
	
	    clear_map(&data.allocation_map)
	case .Resize, .Resize_Non_Zeroed:
		if old_memory != result_ptr {
			delete_key(&data.allocation_map, old_memory)
		}
		data.allocation_map[result_ptr] = Groop_Allocator_Entry{
			memory = result_ptr,
			size = size,
			mode = mode,
			alignment = alignment,
			err = err,
			location = loc,
		}
	case .Query_Features:
		set := (^mem.Allocator_Mode_Set)(old_memory)
		if set != nil {
			set^ = {.Alloc, .Alloc_Non_Zeroed, .Free, .Free_All, .Resize, .Query_Features, .Query_Info}
		}
		return nil, nil

	case .Query_Info:
		unreachable()
	}
	return
}
