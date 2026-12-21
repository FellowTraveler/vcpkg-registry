# ZeroMQ with Iroh for Open-Transactions

This example uses the OT registries and routes only `zeromq` to the test registry.
Port `4.3.5#22` retains upstream 4.3.5 by default. The optional `iroh` feature
selects Open-Transactions/libzmq at `8a9262566ea2b8ed351d4050b1763f794a574b74`
and enables the draft API. That fork identifies itself as 4.3.6. Use
`zmq_has("iroh")` to detect support. CURVE and libsodium remain enabled in this example.

## Try the example

Use a native Linux or macOS environment with CMake, Ninja, a C++ toolchain,
a current stable Rust toolchain including Cargo, and a bootstrapped vcpkg.
Set VCPKG_ROOT to its checkout. The initial build downloads locked Rust
dependencies. No separate iroh port or daemon is needed.

From this directory run

```sh
cmake -S . -B out -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_TOOLCHAIN_FILE="$VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake"
cmake --build out
ctest --test-dir out -V
```

Expect `curve=1  iroh=1`. The test derives a public key locally without
opening a network listener. Use separate private identities for real peers.

## Integrate with an existing OT checkout

1. In `vcpkg.json`, add `iroh` to the existing `zeromq` features alongside
   `curve` and `sodium`. Keep `default-features` false.
2. In `vcpkg-configuration.json`, remove only `zeromq` from the existing
   OT registry package list and append the last registry object in the
   example configuration. Keep the other baselines in your checkout.
3. Use a fresh CMake build directory. Existing consumers of
   `find_package(ZeroMQ CONFIG REQUIRED)` and `libzmq-static` need no manual
   Rust link flags. Use matching headers and libraries from the same install.

The registry reference is a branch in a fork. The version database pins the
port tree and the port verifies the libzmq archive with SHA-512.
For rollback restore both manifest edits and configure in a clean directory.
