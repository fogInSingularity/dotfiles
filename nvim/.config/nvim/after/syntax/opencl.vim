" Extend Neovim's C-based OpenCL syntax with kernel qualifiers and built-in types.
syntax keyword openclStorageClass kernel __kernel global __global local __local
syntax keyword openclStorageClass constant __constant private __private generic __generic
syntax keyword openclStorageClass read_only __read_only write_only __write_only read_write __read_write
syntax keyword openclStorageClass pipe __pipe
syntax keyword openclType uchar ushort uint ulong half
syntax keyword openclType size_t ptrdiff_t intptr_t uintptr_t
syntax keyword openclType sampler_t event_t clk_event_t queue_t reserve_id_t ndrange_t
syntax keyword openclType image1d_t image1d_buffer_t image1d_array_t image2d_t image2d_array_t image3d_t
syntax keyword openclType image2d_depth_t image2d_array_depth_t
syntax keyword openclType image2d_msaa_t image2d_array_msaa_t image2d_msaa_depth_t image2d_array_msaa_depth_t
syntax keyword openclType atomic_int atomic_uint atomic_long atomic_ulong atomic_float atomic_double
syntax keyword openclType atomic_flag atomic_intptr_t atomic_uintptr_t atomic_size_t atomic_ptrdiff_t
syntax match openclType /\<\%(char\|uchar\|short\|ushort\|int\|uint\|long\|ulong\|float\|double\|half\)\%(2\|3\|4\|8\|16\)\>/
syntax keyword openclFunction get_work_dim get_global_size get_global_id get_local_size get_local_id
syntax keyword openclFunction get_num_groups get_group_id get_global_offset get_global_linear_id get_local_linear_id
syntax keyword openclFunction barrier work_group_barrier sub_group_barrier mem_fence read_mem_fence write_mem_fence
syntax keyword openclFunction async_work_group_copy async_work_group_strided_copy wait_group_events
syntax keyword openclConstant CLK_LOCAL_MEM_FENCE CLK_GLOBAL_MEM_FENCE CLK_IMAGE_MEM_FENCE
syntax keyword openclConstant CLK_NORMALIZED_COORDS_TRUE CLK_NORMALIZED_COORDS_FALSE
syntax keyword openclConstant CLK_ADDRESS_NONE CLK_ADDRESS_CLAMP_TO_EDGE CLK_ADDRESS_CLAMP
syntax keyword openclConstant CLK_ADDRESS_REPEAT CLK_ADDRESS_MIRRORED_REPEAT
syntax keyword openclConstant CLK_FILTER_NEAREST CLK_FILTER_LINEAR

highlight default link openclStorageClass StorageClass
highlight default link openclType Type
highlight default link openclFunction Function
highlight default link openclConstant Constant
