if("iroh" IN_LIST FEATURES)
    vcpkg_from_github(
        OUT_SOURCE_PATH SOURCE_PATH
        REPO Open-Transactions/libzmq
        REF 8a9262566ea2b8ed351d4050b1763f794a574b74
        SHA512 c0b2e19fe90d0c5bb1aa2c8c6c7da19d90261ca7176fdc2c29682c0da9d30669e313f4c6fe7af01cf30cda7eda0a400479605e05603cbedd1d093ade4addccea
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
    find_program(IROH_CARGO cargo REQUIRED)
    list(APPEND IROH_OPTIONS -DENABLE_IROH=ON "-DIROH_CARGO=${IROH_CARGO}")
else()
    vcpkg_from_github(
        OUT_SOURCE_PATH SOURCE_PATH
        REPO zeromq/libzmq
        REF "v${VERSION}"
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

vcpkg_cmake_configure(
    SOURCE_PATH "${SOURCE_PATH}"
    OPTIONS
        # libzmq defaults to C++11. libc++ defines std::map comparator helpers
        # differently below C++14, so mixing C++11 libzmq with C++14+ code
        # that uses the same std::map instantiations is an ODR violation.
        -DCMAKE_CXX_STANDARD=23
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

# The companion archive is in the link interface, not an imported target.
# Distinguish the two paths before vcpkg merges the exported interfaces.
if("iroh" IN_LIST FEATURES AND BUILD_STATIC AND NOT DEFINED VCPKG_BUILD_TYPE)
    vcpkg_replace_string(
        "${CURRENT_PACKAGES_DIR}/debug/lib/cmake/ZeroMQ/ZeroMQTargets.cmake"
        [[${_IMPORT_PREFIX}/lib/libzmq_iroh.a]]
        [[${_IMPORT_PREFIX}/debug/lib/libzmq_iroh.a]]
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
