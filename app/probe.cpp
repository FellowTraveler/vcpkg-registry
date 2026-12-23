// SPDX-License-Identifier: MPL-2.0
#include <zmq.h>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <thread>
#include <vector>
#ifdef __ANDROID__
#include <jni.h>
#include <android/log.h>
#include "endpoint.inc"
#define LOG(...) __android_log_print(ANDROID_LOG_INFO, "IrohLab", __VA_ARGS__)
#else
#define LOG(...) std::fprintf(stderr, __VA_ARGS__)
#endif
#define REQUIRE(x) do { if (!(x)) { LOG("failed line %d errno %d\n", __LINE__, zmq_errno()); return __LINE__; } } while(0)
using Clock = std::chrono::steady_clock;
static long elapsed(Clock::time_point start) {
    return std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now()-start).count();
}
#ifdef __ANDROID__
extern "C" JNIEXPORT jint JNICALL
Java_org_zeromq_lab_Check_verify(JNIEnv *env, jclass, jobject app, jobject)
{
    REQUIRE(zmq_iroh_init_android(env, app) == 0);
    constexpr bool client = true;
#else
int main()
{
    constexpr bool client = false;
#endif
    unsigned char seed[32];
    auto f = std::fopen("/dev/urandom", "rb");
    REQUIRE(f && std::fread(seed, 1, 32, f) == 32);
    std::fclose(f);
    auto c = zmq_ctx_new();
    REQUIRE(c && !zmq_ctx_set(c, ZMQ_IROH_DISCOVERY, 0) && !zmq_ctx_set(c, ZMQ_IROH_RELAY_MODE, 0));
    auto s = zmq_socket(c, ZMQ_PAIR);
    REQUIRE(s && !zmq_setsockopt(s, ZMQ_IROH_SECRETKEY, seed, sizeof seed));
    int ms = client ? 35000 : 300000, off = -1;
    REQUIRE(!zmq_setsockopt(s, ZMQ_RECONNECT_IVL, &off, sizeof off));
    REQUIRE(!zmq_setsockopt(s, ZMQ_RCVTIMEO, &ms, sizeof ms));
    REQUIRE(!zmq_setsockopt(s, ZMQ_SNDTIMEO, &ms, sizeof ms));
#ifdef __ANDROID__
    REQUIRE(!zmq_setsockopt(s, ZMQ_IROH_CONNECT_ADDR, hint, sizeof hint));
    REQUIRE(!zmq_connect(s, endpoint));
#else
    REQUIRE(!zmq_bind(s, "iroh://*/upload"));
    char uri[128]; size_t len = sizeof uri;
    REQUIRE(!zmq_getsockopt(s, ZMQ_LAST_ENDPOINT, uri, &len));
    int port = 0; len = sizeof port;
    REQUIRE(!zmq_getsockopt(s, ZMQ_IROH_BOUND_PORT, &port, &len) && port > 0);
    std::printf("const char endpoint[] = R\"(%s)\";\nconst char hint[] = \"10.0.2.2:%d\";\n", uri, port);
    std::fflush(stdout);
#endif
    std::vector<unsigned char> expected(65536), got(65536);
    auto bulk = Clock::now();
    for (int i=0; i<517; ++i) {
        int n = i==0 ? 64 : i<5 ? 2587 : 65536;
        if (client && i>0 && i<5) std::this_thread::sleep_for(std::chrono::seconds(6));
        auto start = Clock::now();
        if (i==5) bulk = start;
        std::memcpy(expected.data(), &i, sizeof i);
        bool ack = i<5 || i==516;
        if(client) {
            REQUIRE(zmq_send(s, expected.data(), n, 0)==n);
            int reply = -1;
            if(ack) REQUIRE(zmq_recv(s,&reply,sizeof reply,0)==sizeof reply && reply==i);
            if(ack) LOG("seq=%d bytes=%d ack_ms=%ld\n",i,n,elapsed(start));
        } else {
            REQUIRE(zmq_recv(s,got.data(),got.size(),0)==n);
            REQUIRE(!std::memcmp(got.data(),expected.data(),n));
            if(ack) REQUIRE(zmq_send(s,&i,sizeof i,0)==sizeof i);
        }
    }
    LOG("verified 32 MiB in %ld ms\n",elapsed(bulk));
    unsigned char done = 1;
    if (client) {
        REQUIRE(zmq_send(s, &done, 1, 0) == 1);
    } else {
        done = 0;
        REQUIRE(zmq_recv(s, &done, 1, 0) == 1 && done == 1);
    }
    REQUIRE(!zmq_close(s) && !zmq_ctx_term(c));
    return 0;
}
