if (WIN32)
  file(GLOB PLATFORM_HEADER_FILES win32/*.h)
  file(GLOB PLATFORM_SOURCE_FILES win32/*.cpp)
elseif (APPLE)
  if (CMAKE_SYSTEM_NAME STREQUAL "iOS")
    file(GLOB PLATFORM_SOURCE_FILES ios/*.mm)
    file(GLOB PLATFORM_HEADER_FILES ios/*.h)
    # iOS also needs posix files (like defines.cpp)
    file(GLOB POSIX_CPP_FILES posix/*.cpp)
    file(GLOB POSIX_HEADER_FILES posix/*.h)
    list(APPEND PLATFORM_SOURCE_FILES ${POSIX_CPP_FILES})
    list(APPEND PLATFORM_HEADER_FILES ${POSIX_HEADER_FILES})
  else()
    file(GLOB PLATFORM_HEADER_FILES posix/*.h)
    file(GLOB PLATFORM_SOURCE_FILES posix/*.cpp)
  endif()
else ()
  file(GLOB PLATFORM_HEADER_FILES posix/*.h)
  file(GLOB PLATFORM_SOURCE_FILES posix/*.cpp)
endif ()

file(GLOB HEADERS *.h ${PLATFORM_HEADER_FILES})
file(GLOB SOURCE_FILES *.cpp)

# Separate .cpp platform files from .mm files (like visage_windowing does)
set(PLATFORM_CPP_FILES "")
set(PLATFORM_MM_FILES "")
if (PLATFORM_SOURCE_FILES)
  foreach(FILE ${PLATFORM_SOURCE_FILES})
    get_filename_component(FILE_EXT ${FILE} EXT)
    if (FILE_EXT STREQUAL ".mm")
      list(APPEND PLATFORM_MM_FILES ${FILE})
    else()
      list(APPEND PLATFORM_CPP_FILES ${FILE})
    endif()
  endforeach()
endif()

# Add platform .cpp files to amalgamation
if (PLATFORM_CPP_FILES)
  list(APPEND SOURCE_FILES ${PLATFORM_CPP_FILES})
endif()

if (VISAGE_AMALGAMATED_BUILD)
  amalgamate_sources(AMALGAMATED ${CMAKE_CURRENT_BINARY_DIR}/visage_utils_amalgamated "${SOURCE_FILES}")
  set(SOURCE_FILES ${AMALGAMATED})
endif()

# Add .mm files separately (not amalgamated) - same approach as visage_windowing
if (PLATFORM_MM_FILES)
  list(APPEND SOURCE_FILES ${PLATFORM_MM_FILES})
endif()

amalgamate_headers(${VISAGE_INCLUDE}/visage/utils.h "${HEADERS}")
list(APPEND HEADERS ${VISAGE_INCLUDE}/visage/utils.h)

add_library(VisageUtils OBJECT ${SOURCE_FILES} ${HEADERS})
target_include_directories(VisageUtils PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
add_library(VisageUtilsDefinitions INTERFACE)
set_target_properties(VisageUtils PROPERTIES FOLDER "visage")

visage_add_test_target(
  TARGET VisageUtilsTests
  TEST_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/tests
)
