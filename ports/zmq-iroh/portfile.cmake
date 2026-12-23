vcpkg_check_linkage(ONLY_STATIC_LIBRARY)

vcpkg_from_github(
    OUT_SOURCE_PATH SOURCE_PATH
    REPO Open-Transactions/zmq-iroh
    REF "v${VERSION}"
    SHA512 71fb939394139fd9dbffcd7f3a4b3c702559bb5f21ee98a35395bd1e6e5fcf1818874fb01d46505117e27a06fb4cbc2d224a9d780c4556ad24ccf2cdcadc0918
    HEAD_REF main
)

set(ZMQ_IROH_OPTIONS "")

# With no explicit deployment target, Cargo's C dependencies can use
# the SDK version instead of the native compiler's lower default.
if(VCPKG_TARGET_IS_OSX AND NOT VCPKG_OSX_DEPLOYMENT_TARGET AND NOT DEFINED ENV{MACOSX_DEPLOYMENT_TARGET})
    execute_process(COMMAND xcrun clang -dM -E -x c /dev/null
        OUTPUT_VARIABLE macros COMMAND_ERROR_IS_FATAL ANY)
    if(macros MATCHES "__ENVIRONMENT_MAC_OS_X_VERSION_MIN_REQUIRED__ ([0-9]+)")
        math(EXPR major "${CMAKE_MATCH_1} / 10000")
        math(EXPR minor "(${CMAKE_MATCH_1} / 100) % 100")
        list(APPEND ZMQ_IROH_OPTIONS "-DCMAKE_OSX_DEPLOYMENT_TARGET=${major}.${minor}")
    endif()
endif()

if(VCPKG_TARGET_IS_WINDOWS)
    if(NOT HOST_TRIPLET MATCHES "^${VCPKG_TARGET_ARCHITECTURE}-windows")
        message(FATAL_ERROR "zmq-iroh requires a matching native Windows host")
    endif()
    find_program(ZMQ_IROH_CARGO cargo HINTS "$ENV{CARGO_HOME}/bin" "$ENV{USERPROFILE}/.cargo/bin" REQUIRED)
    get_filename_component(cargo_dir "${ZMQ_IROH_CARGO}" DIRECTORY)
    vcpkg_add_to_path(PREPEND "${cargo_dir}")
    # Rust's MSVC targets always link the release CRT, also in debug builds.
    set(VCPKG_POLICY_SKIP_CRT_LINKAGE_CHECK enabled)
    if(VCPKG_CRT_LINKAGE STREQUAL "static")
        set(ENV{RUSTFLAGS} "$ENV{RUSTFLAGS} -Ctarget-feature=+crt-static")
    endif()
else()
    find_program(ZMQ_IROH_CARGO cargo REQUIRED)
endif()

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        -DZMQ_IROH_INSTALL_LICENSES=OFF
        "-DZMQ_IROH_CARGO=${ZMQ_IROH_CARGO}"
        ${ZMQ_IROH_OPTIONS}
)

vcpkg_cmake_install()

vcpkg_cmake_config_fixup(CONFIG_PATH lib/cmake/zmq-iroh)

vcpkg_fixup_pkgconfig()

file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/include" "${CURRENT_PACKAGES_DIR}/debug/share")

vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE" "${SOURCE_PATH}/NOTICE")
