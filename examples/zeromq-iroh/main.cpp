#include <zmq.h>
#include <cstdio>

int main()
{
    int major, minor, patch;
    zmq_version(&major, &minor, &patch);
    std::printf("libzmq %d.%d.%d  curve=%d  iroh=%d\n",
                major, minor, patch, zmq_has("curve"), zmq_has("iroh"));
    if (!zmq_has("curve") || !zmq_has("iroh"))
        return 1;
    void *ctx = zmq_ctx_new();
    if (!ctx)
        return 2;
    void *s = zmq_socket(ctx, ZMQ_PAIR);
    // Use a fixed test seed only for public key derivation. No listening socket or public discovery.
    unsigned char seed[32] = {1}, id[32] = {};
    size_t n = sizeof id;
    const bool ok = s && !zmq_setsockopt(s, ZMQ_IROH_SECRETKEY, seed, sizeof seed)
                    && !zmq_getsockopt(s, ZMQ_IROH_PUBLICKEY, id, &n)
                    && n == sizeof id;
    if (s)
        zmq_close(s);
    zmq_ctx_term(ctx);
    return ok ? 0 : 3;
}
