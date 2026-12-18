LELA_ROOT := ..
LUA_SRCS  := $(filter-out $(LELA_ROOT)/lib/lua54/src/lua.c $(LELA_ROOT)/lib/lua54/src/luac.c,$(wildcard $(LELA_ROOT)/lib/lua54/src/*.c))
HOST_SRCS := \
    $(LELA_ROOT)/LelaKartHost/third_party/lgfx_miniz.c \
    $(LELA_ROOT)/LelaKartHost/third_party/lgfx_pngle.c \
    $(LELA_ROOT)/src/gui/game/LuaRenderer3D.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostAudio.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostNet.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostWebServer.cpp \
    $(LELA_ROOT)/LelaKartHost/LelaHostEngine.cpp \
    sdl_main.cpp

INCS := -I$(LELA_ROOT)/lib/lua54/src -I$(LELA_ROOT)/LelaKartHost -I$(LELA_ROOT)/LelaKartHost/third_party -I$(LELA_ROOT)/src/gui/game
CFLAGS := -O3 -ffast-math -DLUA_USE_POSIX
CXXFLAGS := -O3 -ffast-math -std=c++17
LIBS := -ldl -lpthread -lm

.PHONY: host arm64 clean

host:
	mkdir -p build_host
	gcc $(CFLAGS) $(INCS) -c $(LUA_SRCS) $(filter %.c,$(HOST_SRCS))
	mv *.o build_host/
	g++ $(CXXFLAGS) $(INCS) build_host/*.o $(filter %.cpp,$(HOST_SRCS)) -o lolakart_host $(LIBS)

arm64:
	mkdir -p build_arm64 dist/lolakart
	aarch64-linux-gnu-gcc $(CFLAGS) $(INCS) -c $(LUA_SRCS) $(filter %.c,$(HOST_SRCS))
	mv *.o build_arm64/
	aarch64-linux-gnu-g++ $(CXXFLAGS) $(INCS) build_arm64/*.o $(filter %.cpp,$(HOST_SRCS)) -o dist/lolakart/lolakart $(LIBS)

clean:
	rm -rf build_host build_arm64 lolakart_host dist/lolakart/lolakart *.o
