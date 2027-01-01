CXXFLAGS ?= -O2
CXXFLAGS += -shared -fPIC -std=c++2b -Wall -Wno-c++11-narrowing -Wno-unused-parameter
# no STB_GNU_UNIQUE symbols: glibc never unloads a library that has them
CXXFLAGS += -fno-gnu-unique
# every symbol is looked up when it is loaded: one that Hyprland does not export makes the load fail,
# instead of ending the session the first time it is called
CXXFLAGS += -Wl,-z,now
INCLUDES = `pkg-config --cflags pixman-1 libdrm hyprland libinput libudev wayland-server xkbcommon cairo lua5.5`

mac-motion.so: main.cpp Spring.hpp Funnel.hpp Momentum.hpp Shake.hpp Cursor.hpp Access.hpp
	$(CXX) $(CXXFLAGS) $(LDFLAGS) $(INCLUDES) main.cpp -o $@.new -lXcursor
	mv -f $@.new $@

# with the frame recorder the tests use
mac-motion-test.so: main.cpp Spring.hpp Funnel.hpp Momentum.hpp Shake.hpp Cursor.hpp Access.hpp
	$(CXX) $(CXXFLAGS) -DMM_TEST $(LDFLAGS) $(INCLUDES) main.cpp -o $@.new -lXcursor
	mv -f $@.new $@

clean:
	rm -f mac-motion.so mac-motion-test.so

.PHONY: clean
