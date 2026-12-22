if("iroh" IN_LIST FEATURES)
    vcpkg_from_github(
        OUT_SOURCE_PATH SOURCE_PATH
        REPO Open-Transactions/libzmq
        REF dc69e3f113d5ca84f6a2b15bddab217593290811
        SHA512 b0c7dd4f8433b9b1d2b532653d23da0545bba505cf7c76459d6b2687209a86ad8dcec93deabbb45c453ccb91ba5ae2df04580104917d6952bf7b5442ff8f2bee
    )
    # With no explicit deployment target, Cargo's C dependencies can use
    # the SDK version instead of the native compiler's lower default.
    if(VCPKG_TARGET_IS_OSX AND NOT VCPKG_OSX_DEPLOYMENT_TARGET AND NOT DEFINED ENV{MACOSX_DEPLOYMENT_TARGET})
        execute_process(COMMAND xcrun clang -dM -E -x c /dev/null
            OUTPUT_VARIABLE macros COMMAND_ERROR_IS_FATAL ANY)
        if(macros MATCHES "__ENVIRONMENT_MAC_OS_X_VERSION_MIN_REQUIRED__ ([0-9]+)")
            math(EXPR major "${CMAKE_MATCH_1} / 10000")
            math(EXPR minor "(${CMAKE_MATCH_1} / 100) % 100")
            list(APPEND IROH_OPTIONS "-DCMAKE_OSX_DEPLOYMENT_TARGET=${major}.${minor}")
        endif()
    endif()
    if(VCPKG_TARGET_IS_WINDOWS)
        if(NOT HOST_TRIPLET MATCHES "^${VCPKG_TARGET_ARCHITECTURE}-windows")
            message(FATAL_ERROR "zeromq[iroh] requires a matching native Windows host")
        endif()
        list(APPEND IROH_OPTIONS -DENABLE_CPACK=OFF)
        find_program(IROH_CARGO cargo HINTS "$ENV{CARGO_HOME}/bin" "$ENV{USERPROFILE}/.cargo/bin" REQUIRED)
        get_filename_component(cargo_dir "${IROH_CARGO}" DIRECTORY)
        vcpkg_add_to_path(PREPEND "${cargo_dir}")
        # As in OT's iroh port, Rust uses the release CRT even in its dev
        # profile. Only static builds install that archive. The C++ library
        # retains the triplet CRT and each side frees its own allocations.
        if(VCPKG_LIBRARY_LINKAGE STREQUAL "static" AND NOT VCPKG_BUILD_TYPE STREQUAL "release")
            set(VCPKG_POLICY_SKIP_CRT_LINKAGE_CHECK enabled)
        endif()
        if(VCPKG_CRT_LINKAGE STREQUAL "static")
            set(ENV{RUSTFLAGS} "$ENV{RUSTFLAGS} -Ctarget-feature=+crt-static")
        endif()
    else()
        find_program(IROH_CARGO cargo REQUIRED)
    endif()
    list(APPEND IROH_OPTIONS -DENABLE_IROH=ON "-DIROH_CARGO=${IROH_CARGO}")
else()
    vcpkg_from_github(
        OUT_SOURCE_PATH SOURCE_PATH
        REPO zeromq/libzmq
        # The registry date identifies the OT snapshot, not an upstream tag.
        REF "v4.3.5"
        SHA512 108d9c5fa761c111585c30f9c651ed92942dda0ac661155bca52cc7b6dbeb3d27b0dd994abde206eacfc3bc88d19ed24e45b291050c38469e34dca5f8c9a037d
        PATCHES
            fix-arm.patch
            fix-cmake4.patch
    )
endif()

string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "static" BUILD_STATIC)
string(COMPARE EQUAL "${VCPKG_LIBRARY_LINKAGE}" "dynamic" BUILD_SHARED)

vcpkg_check_features(
    OUT_FEATURE_OPTIONS FEATURE_OPTIONS
    FEATURES
        sodium            WITH_LIBSODIUM
        draft             ENABLE_DRAFTS
        websockets        ENABLE_WS
        websockets-secure WITH_TLS
        curve             ENABLE_CURVE
)

set(PLATFORM_OPTIONS "")
if(VCPKG_TARGET_IS_MINGW)
    list(APPEND PLATFORM_OPTIONS "-DCMAKE_SYSTEM_VERSION=6.0" "-DZMQ_HAVE_IPC=0")
endif()

vcpkg_find_acquire_program(PKGCONFIG)

# Avoid host standard-library module discovery when cross-compiling with the NDK.
set(zmq_cxx 23)
if(VCPKG_TARGET_IS_ANDROID AND "iroh" IN_LIST FEATURES)
    set(zmq_cxx 17)
endif()

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        # libzmq defaults to C++11. libc++ defines std::map comparator helpers
        # differently below C++14, so mixing C++11 libzmq with C++14+ code
        # that uses the same std::map instantiations is an ODR violation.
        -DCMAKE_CXX_STANDARD=${zmq_cxx}
        -DZMQ_BUILD_TESTS=OFF
        -DBUILD_STATIC=${BUILD_STATIC}
        -DBUILD_SHARED=${BUILD_SHARED}
        -DWITH_PERF_TOOL=OFF
        -DWITH_DOCS=OFF
        -DWITH_NSS=OFF
        -DWITH_LIBBSD=OFF
        -DCMAKE_REQUIRE_FIND_PACKAGE_GnuTLS=ON
        -DWITH_LIBSODIUM_STATIC=${BUILD_STATIC}
        ${FEATURE_OPTIONS}
        ${IROH_OPTIONS}
        ${PLATFORM_OPTIONS}
        "-DPKG_CONFIG_EXECUTABLE=${PKGCONFIG}"
    OPTIONS_DEBUG
        "-DCMAKE_PDB_OUTPUT_DIRECTORY=${CURRENT_BUILDTREES_DIR}/${TARGET_TRIPLET}-dbg"
    MAYBE_UNUSED_VARIABLES
        CMAKE_REQUIRE_FIND_PACKAGE_GnuTLS
        WITH_LIBBSD
        WITH_PERF_TOOL
        WITH_TLS
)

vcpkg_cmake_install()

vcpkg_copy_pdbs()

if(VCPKG_TARGET_IS_WINDOWS AND BUILD_SHARED AND "curve" IN_LIST FEATURES)
    vcpkg_copy_tools(TOOL_NAMES curve_keygen AUTO_CLEAN)
endif()

# The companion archive is in the link interface, not an imported target.
# Distinguish the two paths before vcpkg merges the exported interfaces.
if("iroh" IN_LIST FEATURES AND BUILD_STATIC AND NOT DEFINED VCPKG_BUILD_TYPE)
    if(VCPKG_TARGET_IS_WINDOWS)
        set(iroh_config CMake)
        set(iroh_archive zmq_iroh.lib)
    else()
        set(iroh_config lib/cmake/ZeroMQ)
        set(iroh_archive libzmq_iroh.a)
    endif()
    vcpkg_replace_string(
        "${CURRENT_PACKAGES_DIR}/debug/${iroh_config}/ZeroMQTargets.cmake"
        "\${_IMPORT_PREFIX}/lib/${iroh_archive}"
        "\${_IMPORT_PREFIX}/debug/lib/${iroh_archive}"
    )
endif()

if(VCPKG_TARGET_IS_WINDOWS)
    vcpkg_cmake_config_fixup(CONFIG_PATH CMake)
else()
    vcpkg_cmake_config_fixup(CONFIG_PATH lib/cmake/ZeroMQ)
endif()

file(COPY
    "${CMAKE_CURRENT_LIST_DIR}/vcpkg-cmake-wrapper.cmake"
    DESTINATION "${CURRENT_PACKAGES_DIR}/share/${PORT}"
)

if(VCPKG_LIBRARY_LINKAGE STREQUAL "static")
    file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/bin" "${CURRENT_PACKAGES_DIR}/debug/bin")
endif()

# Handle copyright
if("iroh" IN_LIST FEATURES)
    vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE" "${SOURCE_PATH}/src/iroh/NOTICE")
else()
    vcpkg_install_copyright(FILE_LIST "${SOURCE_PATH}/LICENSE")
endif()
file(REMOVE_RECURSE "${CURRENT_PACKAGES_DIR}/debug/include" "${CURRENT_PACKAGES_DIR}/debug/share" "${CURRENT_PACKAGES_DIR}/share/zmq")

vcpkg_fixup_pkgconfig()
