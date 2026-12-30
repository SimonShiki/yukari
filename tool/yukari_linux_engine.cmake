# Replaces the bundled libflutter_linux_gtk.so with the cached patched build
# from tool/linux_engine.py when present. Runs at install time so fetching or
# clearing the cache takes effect without reconfiguring CMake.
function(yukari_apply_linux_engine)
  include("${CMAKE_CURRENT_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
  find_package(Python3 COMPONENTS Interpreter QUIET)
  if(NOT Python3_FOUND)
    return()
  endif()

  if("${FLUTTER_TARGET_PLATFORM}" STREQUAL "linux-arm64" OR
      CMAKE_SYSTEM_PROCESSOR MATCHES "^(aarch64|arm64|ARM64)$")
    set(YUKARI_LINUX_ARCH "arm64")
  else()
    set(YUKARI_LINUX_ARCH "x64")
  endif()
  string(TOLOWER "${CMAKE_BUILD_TYPE}" YUKARI_BUILD_MODE)

  install(CODE "
    execute_process(
      COMMAND \"${Python3_EXECUTABLE}\" \"${PROJECT_DIR}/tool/linux_engine.py\" install
        --flutter-root \"${FLUTTER_ROOT}\"
        --arch \"${YUKARI_LINUX_ARCH}\"
        --mode \"${YUKARI_BUILD_MODE}\"
        --dest \"${INSTALL_BUNDLE_LIB_DIR}/libflutter_linux_gtk.so\"
      RESULT_VARIABLE _yukari_engine_rc
    )
    if(NOT _yukari_engine_rc EQUAL 0)
      message(FATAL_ERROR \"Failed to apply patched Flutter Linux engine (exit \${_yukari_engine_rc})\")
    endif()
  " COMPONENT Runtime)
endfunction()
