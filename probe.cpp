// SPDX-License-Identifier: MPL-2.0
// Disposable identities, discovery disabled. Exchange only sequence numbers.
#include <zmq.h>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>

static void require(bool ok)
{
    if (!ok) {
        std::fprintf(stderr, "probe failed (%s)\n", zmq_strerror(zmq_errno()));
        std::exit(1);
    }
}

int main(int argc, char **argv)
{
    require(argc == 1 || argc == 2);
    const bool server = argc == 1;
    unsigned char seed[32];
    auto *f = std::fopen("/dev/urandom", "rb");
    require(f && std::fread(seed, sizeof seed, 1, f) == 1);
    std::fclose(f);
    auto *ctx = zmq_ctx_new();
    require(ctx && !zmq_ctx_set(ctx, ZMQ_IROH_TRACING, 1));
    auto *s = zmq_socket(ctx, server ? ZMQ_REP : ZMQ_REQ);
    auto set = [s](int key, int value) {
        require(!zmq_setsockopt(s, key, &value, sizeof value));
    };
    set(ZMQ_RCVTIMEO, server ? 180000 : 30000);
    set(ZMQ_SNDTIMEO, 10000);
    set(ZMQ_RECONNECT_IVL, -1);
    set(ZMQ_LINGER, 2000);
    set(ZMQ_IROH_DISCOVERY, ZMQ_IROH_DISCOVERY_NONE);
    const char url[] = "https://use1-1.relay.n0.iroh.link./";
    require(!zmq_setsockopt(s, ZMQ_IROH_SECRETKEY, seed, sizeof seed));
    require(!zmq_setsockopt(s, ZMQ_IROH_RELAY_URL, url, sizeof url));
    set(ZMQ_IROH_RELAY_MODE, ZMQ_IROH_RELAY_CUSTOM);
    if (server) {
        require(!zmq_bind(s, "iroh://*/ping"));
        char endpoint[128];
        size_t len = sizeof endpoint;
        require(!zmq_getsockopt(s, ZMQ_LAST_ENDPOINT, endpoint, &len));
        std::puts(endpoint);
        std::fflush(stdout);
    } else {
        require(!zmq_setsockopt(s, ZMQ_IROH_CONNECT_RELAY, url, sizeof url));
        require(!zmq_connect(s, argv[1]));
    }
    std::string peer;
    for (int i=0; i<150; ++i) {
        if (!server) {
            std::this_thread::sleep_for(std::chrono::milliseconds(150));
            require(zmq_send(s, &i, sizeof i, 0) == sizeof i);
        }
        zmq_msg_t msg;
        require(!zmq_msg_init(&msg));
        require(zmq_msg_recv(&msg, s, 0) == sizeof i);
        require(!std::memcmp(zmq_msg_data(&msg), &i, sizeof i));
        const char *key = zmq_msg_gets(&msg, "Peer-Address");
        require(key && (peer.empty() || peer == key));
        peer = key;
        require(!zmq_msg_close(&msg));
        if (server)
            require(zmq_send(s, &i, sizeof i, 0) == sizeof i);
    }
    if (server) {
        char ack;
        require(zmq_recv(s, &ack, 1, 0) == 1 && ack == '!');
    } else
        require(zmq_send(s, "!", 1, 0) == 1);
    require(!zmq_close(s) && !zmq_ctx_term(ctx));
    std::fprintf(stderr,"150 ordered exchanges completed\n");
}
