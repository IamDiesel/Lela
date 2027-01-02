LOCAL_PATH := $(call my-dir)
LELA_ROOT  := $(LOCAL_PATH)/../../../../..

include $(CLEAR_VARS)
LOCAL_MODULE := lolakart

LUA_RAW := $(wildcard $(LELA_ROOT)/lib/lua54/src/*.c)
LUA_SRC := $(filter-out %/lua.c %/luac.c,$(LUA_RAW))

LOCAL_SRC_FILES := \
    $(LUA_SRC) \
    $(LELA_ROOT)/LelaKartHost/third_party/lgfx_miniz.c \
    $(LELA_ROOT)/LelaKartHost/third_party/lgfx_pngle.c \
    $(LELA_ROOT)/src/gui/game/LuaRenderer3D.cpp \
    $(LELA_ROOT)/src/gui/game/LuaRenderer3DGpu.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostAudio.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostNet.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostWebServer.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostEngine.cpp \
    jni_bridge.cpp

LOCAL_C_INCLUDES := \
    $(LELA_ROOT)/lib/lua54/src \
    $(LELA_ROOT)/LelaKartHost \
    $(LELA_ROOT)/LelaKartHost/third_party \
    $(LELA_ROOT)/src/gui/game

LOCAL_CFLAGS   := -O3 -ffast-math -DNDEBUG -DLUA_USE_POSIX
LOCAL_CPPFLAGS := -O3 -ffast-math -DNDEBUG -std=c++17 -fexceptions -DR3D_GPU -DEGL_EGLEXT_PROTOTYPES
LOCAL_LDLIBS   := -llog -landroid -ljnigraphics -lm -lEGL -lGLESv3 -lnativewindow

include $(BUILD_SHARED_LIBRARY)
