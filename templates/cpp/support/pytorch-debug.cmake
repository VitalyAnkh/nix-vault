# PyTorch 定点单文件 / 多文件 -O0 -g3 调试钩子（保持其余 2500+ 个编译单元为高速 Release）
#
# 用法一（直接通过环境变量指定相对仓库根目录或绝对路径，多文件用冒号或分号分隔）：
#   PYTORCH_DEBUG_FILES="c10/cuda/CUDACachingAllocator.cpp:aten/src/ATen/native/cuda/Dropout.cu" \
#     CMAKE_PROJECT_INCLUDE="$PYTORCH_DEBUG_CMAKE" \
#     pip install -e . -v --no-build-isolation
#
# 用法二（在 agent_space/debug_files.txt 中每行填写一个待调试文件路径，支持 # 注释）：
#   CMAKE_PROJECT_INCLUDE="$PYTORCH_DEBUG_CMAKE" pip install -e . -v --no-build-isolation
#
# 若需使用 cuda-gdb 单步进入 .cu 的 GPU __global__ 核函数内部，附加 PYTORCH_DEBUG_CUDA_G=1。
# 恢复纯 Release 构建时将 CMAKE_PROJECT_INCLUDE="" 重编一次即可。

function(_pytorch_apply_surgical_debug)
  set(_dbg_raw "")

  if(DEFINED ENV{PYTORCH_DEBUG_FILES} AND NOT "$ENV{PYTORCH_DEBUG_FILES}" STREQUAL "")
    string(REPLACE ":" ";" _env_list "$ENV{PYTORCH_DEBUG_FILES}")
    list(APPEND _dbg_raw ${_env_list})
  endif()

  set(_local_list_file "${CMAKE_SOURCE_DIR}/agent_space/debug_files.txt")
  if(EXISTS "${_local_list_file}")
    file(STRINGS "${_local_list_file}" _file_lines)
    foreach(_line IN LISTS _file_lines)
      string(STRIP "${_line}" _line)
      if(NOT "${_line}" STREQUAL "" AND NOT "${_line}" MATCHES "^#")
        list(APPEND _dbg_raw "${_line}")
      endif()
    endforeach()
  endif()

  if("${_dbg_raw}" STREQUAL "")
    message(STATUS "[pytorch-debug] 未指定 PYTORCH_DEBUG_FILES 或 agent_space/debug_files.txt，跳过定点 -O0 -g3 覆盖")
    return()
  endif()

  set(_dbg_files "")
  foreach(_item IN LISTS _dbg_raw)
    string(STRIP "${_item}" _item)
    if(NOT "${_item}" STREQUAL "")
      if(IS_ABSOLUTE "${_item}")
        set(_abs_file "${_item}")
      else()
        set(_abs_file "${CMAKE_SOURCE_DIR}/${_item}")
      endif()
      if(EXISTS "${_abs_file}")
        list(APPEND _dbg_files "${_abs_file}")
      else()
        message(WARNING "[pytorch-debug] 待调试源文件不存在，已跳过: ${_abs_file}")
      endif()
    endif()
  endforeach()
  list(REMOVE_DUPLICATES _dbg_files)

  if("${_dbg_files}" STREQUAL "")
    message(WARNING "[pytorch-debug] 所有指定的待调试源文件均不存在，跳过定点 -O0 -g3 覆盖")
    return()
  endif()

  set(_cuda_dev_dbg "-lineinfo")
  if(DEFINED ENV{PYTORCH_DEBUG_CUDA_G} AND "$ENV{PYTORCH_DEBUG_CUDA_G}" STREQUAL "1")
    set(_cuda_dev_dbg "-G")
  endif()

  set(_candidate_targets c10 c10_cuda torch torch_cpu torch_cuda torch_python shm gloo gloo_cuda kineto)
  set(_active_targets "")
  foreach(_tgt IN LISTS _candidate_targets)
    if(TARGET "${_tgt}")
      list(APPEND _active_targets "${_tgt}")
    endif()
  endforeach()

  if("${_active_targets}" STREQUAL "")
    message(WARNING "[pytorch-debug] 未找到任何已知的 PyTorch 目标，跳过定点 -O0 -g3 覆盖")
    return()
  endif()

  message(STATUS "[pytorch-debug] 对以下编译单元追加定点 -O0 -g3 (${_cuda_dev_dbg}): ${_dbg_files}")
  set_property(SOURCE ${_dbg_files}
    TARGET_DIRECTORY ${_active_targets}
    APPEND PROPERTY COMPILE_OPTIONS
    "$<$<COMPILE_LANGUAGE:C,CXX>:-O0;-g3;-fno-omit-frame-pointer;-fno-inline>"
    "$<$<COMPILE_LANGUAGE:CUDA>:-Xcompiler=-O0,-g3,-fno-omit-frame-pointer;${_cuda_dev_dbg}>"
  )
endfunction()

cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _pytorch_apply_surgical_debug)
