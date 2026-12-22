#include <jni.h>
#include <cerrno>
#include <zmq.h>
#include "api_suite.inc"
extern "C" JNIEXPORT jint JNICALL
Java_org_zeromq_lab_Check_verify(JNIEnv *env, jclass, jobject app, jobject activity)
{
    if (zmq_iroh_init_android(env, activity) != -1 || errno != EINVAL) return 1;
    if (zmq_iroh_init_android(env, app) != 0) return 2;
    if (zmq_iroh_init_android(env, app) != -1 || errno != EBUSY) return 3;
    run_suite(1, nullptr);
    return 0;
}
