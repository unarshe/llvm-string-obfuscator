cmake_minimum_required(VERSION 3.20)

project(StringObfuscationTool
    VERSION 1.0
    LANGUAGES C CXX
)

# Silence modern policy warnings
cmake_policy(SET CMP0075 NEW)

find_package(LLVM REQUIRED CONFIG)

message(STATUS "Found LLVM ${LLVM_PACKAGE_VERSION}")
message(STATUS "Using LLVMConfig.cmake in: ${LLVM_DIR}")

add_definitions(${LLVM_DEFINITIONS})
include_directories(${LLVM_INCLUDE_DIRS})

add_subdirectory(StringObfuscator)
