#include <jni.h>
#include <android/bitmap.h>
#include <android/native_window_jni.h>
#include <stdint.h>
#include <string.h>
#include <string>

#include "LelaHostAudio.h"
#include "LelaHostEngine.h"
#include "LelaHostNet.h"
#include "LuaRenderer3D.h"

extern "C" {

JNIEXPORT jboolean JNICALL
Java_de_lela_kart_MainActivity_nativeInit(JNIEnv* env, jobject,
                                          jstring gamesRoot, jstring gameId,
                                          jstring deviceName, jint webPort) {
    const char* cRoot = env->GetStringUTFChars(gamesRoot, nullptr);
    const char* cId   = env->GetStringUTFChars(gameId, nullptr);
    const char* cDev  = env->GetStringUTFChars(deviceName, nullptr);
    LelaHostEngine::enableHostMenu();
    LelaHostEngine::enableAudioOut();
    LelaHostEngine::enableFrameCap();
    bool ok = LelaHostEngine::init(cRoot ? cRoot : "", cId ? cId : "lola_kart",
                                   cDev ? cDev : "RG353V", (uint16_t)webPort);
    if (cRoot) env->ReleaseStringUTFChars(gamesRoot, cRoot);
    if (cId)   env->ReleaseStringUTFChars(gameId, cId);
    if (cDev)  env->ReleaseStringUTFChars(deviceName, cDev);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeShutdown(JNIEnv*, jobject) {
    LelaHostEngine::shutdown();
}

JNIEXPORT jboolean JNICALL
Java_de_lela_kart_MainActivity_nativeReload(JNIEnv*, jobject) {
    return LelaHostEngine::reloadGame() ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jboolean JNICALL
Java_de_lela_kart_MainActivity_nativeSwitchGame(JNIEnv* env, jobject, jstring gameId) {
    const char* cId = env->GetStringUTFChars(gameId, nullptr);
    bool ok = LelaHostEngine::switchGame(cId ? cId : "lola_kart");
    if (cId) env->ReleaseStringUTFChars(gameId, cId);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jobjectArray JNICALL
Java_de_lela_kart_MainActivity_nativeListGames(JNIEnv* env, jobject) {
    auto list = LelaHostEngine::listGames();
    jclass strCls = env->FindClass("java/lang/String");
    jobjectArray arr = env->NewObjectArray((jsize)list.size(), strCls, nullptr);
    for (size_t i = 0; i < list.size(); i++) {
        std::string item = list[i].id + "|" + list[i].title;
        jstring js = env->NewStringUTF(item.c_str());
        env->SetObjectArrayElement(arr, (jsize)i, js);
        env->DeleteLocalRef(js);
    }
    return arr;
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeSetImu(JNIEnv*, jobject,
                                             jboolean available, jfloat steer,
                                             jfloat pitchBack, jboolean tapEdge) {
    LelaHostEngine::setImuState(available == JNI_TRUE, steer, pitchBack, tapEdge == JNI_TRUE);
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeRecenterImu(JNIEnv*, jobject) {
    LelaHostEngine::recenterImu();
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeSetInput(JNIEnv* env, jobject,
                                              jboolean left, jboolean right,
                                              jboolean up, jboolean down,
                                              jboolean jump, jboolean action,
                                              jboolean drift, jboolean brake, jboolean item,
                                              jboolean confirm, jboolean back,
                                              jboolean start,
                                              jfloat steerAxis, jboolean hasGamepad, jint padBits, jintArray morePads, jintArray rawPads,
                                              jint source, jint touchCount, jintArray touchesXY) {
    LelaHostEngine::InputState st;
    st.left       = (left == JNI_TRUE);
    st.right      = (right == JNI_TRUE);
    st.up         = (up == JNI_TRUE);
    st.down       = (down == JNI_TRUE);
    st.jump       = (jump == JNI_TRUE);
    st.action     = (action == JNI_TRUE);
    st.drift      = (drift == JNI_TRUE);
    st.brake      = (brake == JNI_TRUE);
    st.item       = (item == JNI_TRUE);
    st.confirm    = (confirm == JNI_TRUE);
    st.back       = (back == JNI_TRUE);
    st.start      = (start == JNI_TRUE);
    st.steerAxis  = steerAxis;
    st.hasGamepad = (hasGamepad == JNI_TRUE);
    st.pad        = (uint32_t)padBits;
    if (morePads && env->GetArrayLength(morePads) >= LelaHostEngine::InputState::MORE_PADS) {
        static_assert(sizeof(jint) == sizeof(uint32_t), "Controller-Bits passen nicht");
        env->GetIntArrayRegion(morePads, 0, LelaHostEngine::InputState::MORE_PADS, (jint*)st.morePads);
    }
    if (rawPads && env->GetArrayLength(rawPads) >= LelaHostEngine::InputState::RAW_PADS) {
        env->GetIntArrayRegion(rawPads, 0, LelaHostEngine::InputState::RAW_PADS, (jint*)st.rawPads);
    }
    st.source     = (uint8_t)source;
    int tc = (touchCount < 0) ? 0 : (touchCount > 4 ? 4 : touchCount);
    if (tc > 0 && touchesXY) {
        jint buf[8] = {};
        jsize len = env->GetArrayLength(touchesXY);
        if (len >= tc * 2) {
            env->GetIntArrayRegion(touchesXY, 0, tc * 2, buf);
            st.touchCount = tc;
            for (int i = 0; i < tc; i++) {
                st.touches[i].x = buf[i * 2];
                st.touches[i].y = buf[i * 2 + 1];
            }
        }
    }
    LelaHostEngine::setInputState(st);
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeSetPadInfo(JNIEnv* env, jobject, jint n, jstring id, jstring name) {
    const char* cid = env->GetStringUTFChars(id, nullptr);
    const char* cname = env->GetStringUTFChars(name, nullptr);
    if (cid && cname) LelaHostEngine::setPadInfo(n, cid, cname);
    if (cid) env->ReleaseStringUTFChars(id, cid);
    if (cname) env->ReleaseStringUTFChars(name, cname);
}

static LelaHostEngine::FrameOutput s_last;

JNIEXPORT jintArray JNICALL
Java_de_lela_kart_MainActivity_nativeTickRender(JNIEnv* env, jobject, jobject bmp, jdouble stepSec) {
    LelaHostEngine::setFrameStep(stepSec);
    LelaHostEngine::setNeedPicture(bmp != nullptr);
    const LelaHostEngine::FrameOutput fr = s_last = LelaHostEngine::tickAndRender();
    if (bmp && fr.rgb565 && fr.width > 0 && fr.height > 0) {
        AndroidBitmapInfo info{};
        void* pixels = nullptr;
        if (AndroidBitmap_getInfo(env, bmp, &info) == ANDROID_BITMAP_RESULT_SUCCESS &&
            info.format == ANDROID_BITMAP_FORMAT_RGB_565 &&
            AndroidBitmap_lockPixels(env, bmp, &pixels) == ANDROID_BITMAP_RESULT_SUCCESS && pixels) {
            const int copyW = (fr.width <= (int)info.width) ? fr.width : (int)info.width;
            const int copyH = (fr.height <= (int)info.height) ? fr.height : (int)info.height;
            uint8_t* dstBytes = (uint8_t*)pixels;
            const size_t rowBytes = (size_t)copyW * sizeof(uint16_t);
            for (int y = 0; y < copyH; y++) {
                memcpy(dstBytes + (size_t)y * info.stride,
                       fr.rgb565 + (size_t)y * fr.width,
                       rowBytes);
            }
            AndroidBitmap_unlockPixels(env, bmp);
        }
    }
    jint ret[9] = {
        fr.width,
        fr.height,
        (jint)(fr.fps * 10.0f),
        fr.exitRequested ? 1 : 0,
        fr.smoothFilter ? 1 : 0,
        LelaHostEngine::takeHostMenu() ? 1 : 0,
        LelaHostEngine::takePacketCount(),
        LelaHostEngine::frameCap(),
        LuaRenderer3D::gpuWanted() ? 1 : 0
    };
    jintArray arr = env->NewIntArray(9);
    if (arr) env->SetIntArrayRegion(arr, 0, 9, ret);
    return arr;
}

// Flaeche 0 = Handy, 1 = Fernseher; surface = null gibt sie wieder frei. Beide nur vom Zeichenthread.
JNIEXPORT jboolean JNICALL
Java_de_lela_kart_MainActivity_nativeSetSurface(JNIEnv* env, jobject, jint slot, jobject surface) {
    ANativeWindow* w = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
    const bool ok = R3dGpu::setWindow(slot, w);
    if (w) ANativeWindow_release(w);                 // EGL haelt sie selbst fest
    return ok ? JNI_TRUE : JNI_FALSE;
}

// bmp = null: das letzte Bild des Spiels, egal wer es gezeichnet hat
JNIEXPORT jboolean JNICALL
Java_de_lela_kart_MainActivity_nativeShow(JNIEnv* env, jobject, jint slot, jobject bmp, jfloat l, jfloat t, jfloat r, jfloat b, jboolean smooth) {
    const float rect[4] = { l, t, r, b };
    if (!bmp) return R3dGpu::show(slot, s_last.onGpu ? nullptr : s_last.rgb565, s_last.width, s_last.width, s_last.height, rect, smooth == JNI_TRUE);
    AndroidBitmapInfo info{};
    void* px = nullptr;
    if (AndroidBitmap_getInfo(env, bmp, &info) != ANDROID_BITMAP_RESULT_SUCCESS || info.format != ANDROID_BITMAP_FORMAT_RGB_565 ||
        AndroidBitmap_lockPixels(env, bmp, &px) != ANDROID_BITMAP_RESULT_SUCCESS) return JNI_FALSE;
    const bool ok = R3dGpu::show(slot, (const uint16_t*)px, (int)(info.stride / 2), (int)info.width, (int)info.height, rect, smooth == JNI_TRUE);
    AndroidBitmap_unlockPixels(env, bmp);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeSetScreenAspect(JNIEnv*, jobject, jfloat aspect) {
    LelaHostEngine::setScreenAspect(aspect);
}

JNIEXPORT jboolean JNICALL
Java_de_lela_kart_MainActivity_nativeMayRest(JNIEnv*, jobject) {
    return LelaHostEngine::mayRest() ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jstring JNICALL
Java_de_lela_kart_MainActivity_nativeGetLocalIp(JNIEnv* env, jobject) {
    std::string ip = LelaHostNet::getLocalIp();
    return env->NewStringUTF(ip.c_str());
}

JNIEXPORT jint JNICALL
Java_de_lela_kart_MainActivity_nativeSyncAudioOut(JNIEnv*, jobject, jint available, jint actual) {
    return LelaHostEngine::syncAudioOut(available, actual);
}

JNIEXPORT void JNICALL
Java_de_lela_kart_MainActivity_nativeFillAudio(JNIEnv* env, jobject, jshortArray buf, jint numSamples) {
    if (!buf || numSamples <= 0) return;
    jboolean isCopy = JNI_FALSE;
    jshort* ptr = env->GetShortArrayElements(buf, &isCopy);
    if (ptr) {
        LelaHostAudio::mix((int16_t*)ptr, (size_t)numSamples);
        env->ReleaseShortArrayElements(buf, ptr, 0);
    }
}

} // extern "C"
