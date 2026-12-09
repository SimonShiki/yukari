# Builds the standalone user-space CLI (packages/yukari_cli/bin/yukari_cli.dart)
# with `dart build cli` and installs its runtime/AOT bundle under cli/ in the
# app bundle (`cli/bin/yukari_cli` and `cli/lib/libdartaotyukari_cli.*`).
function(yukari_add_cli)
  include("${CMAKE_CURRENT_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
  set(DART "${FLUTTER_ROOT}/bin/cache/dart-sdk/bin/dart${CMAKE_EXECUTABLE_SUFFIX}")
  set(CORE_DIR "${PROJECT_DIR}/packages/yukari_core")
  set(CLI_DIR "${PROJECT_DIR}/packages/yukari_cli")
  set(OUTPUT_DIR "${PROJECT_BINARY_DIR}/yukari_cli")
  set(EXECUTABLE "${OUTPUT_DIR}/bundle/bin/yukari_cli${CMAKE_EXECUTABLE_SUFFIX}")
  file(GLOB_RECURSE CLI_SOURCES CONFIGURE_DEPENDS
    "${CLI_DIR}/lib/*.dart"
    "${CLI_DIR}/bin/*.dart"
    "${CORE_DIR}/lib/*.dart")

  add_custom_command(
    OUTPUT "${EXECUTABLE}"
    COMMAND "${DART}" build cli
      --target bin/yukari_cli.dart --output "${OUTPUT_DIR}"
    DEPENDS ${CLI_SOURCES} "${PROJECT_DIR}/pubspec.lock" "${CORE_DIR}/hook/build.dart"
    WORKING_DIRECTORY "${CLI_DIR}"
    COMMENT "Building the Yukari CLI"
    VERBATIM)
  add_custom_target(yukari_cli ALL DEPENDS "${EXECUTABLE}")
  # Run after yukari_service so build hooks in .dart_tool never execute concurrently.
  add_dependencies(yukari_cli yukari_service)

  install(DIRECTORY "${OUTPUT_DIR}/bundle/bin/"
    DESTINATION "${CMAKE_INSTALL_PREFIX}/cli/bin"
    USE_SOURCE_PERMISSIONS
    COMPONENT Runtime)
  # Install only the Dart AOT snapshot; omit the unused easytier_ffi native library.
  install(DIRECTORY "${OUTPUT_DIR}/bundle/lib/"
    DESTINATION "${CMAKE_INSTALL_PREFIX}/cli/lib"
    COMPONENT Runtime
    FILES_MATCHING PATTERN "*dartaot*")

  if(WIN32)
    file(WRITE "${CMAKE_CURRENT_BINARY_DIR}/yukari-cli.cmd"
      "@echo off\r\n\"%~dp0cli\\bin\\yukari_cli.exe\" %*\r\n")
    install(FILES "${CMAKE_CURRENT_BINARY_DIR}/yukari-cli.cmd"
      DESTINATION "${CMAKE_INSTALL_PREFIX}"
      COMPONENT Runtime)
  endif()
endfunction()
