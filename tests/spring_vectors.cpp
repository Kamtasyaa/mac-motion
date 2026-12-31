// writes tests/spring-vectors.json from the plugin's solver
#include "../orchard/plugins/mac-motion/Spring.hpp"
#include <cstdio>
#include <initializer_list>
int main() {
    bool first = true;
    puts("[");
    for (double z : {0.3, 0.8, 0.95, 1.0, 1.0000001, 1.6})
        for (double r : {0.14, 0.5, 0.9})
            for (double v : {-12.0, 0.0, 7.5})
                for (double dt : {1 / 240., 1 / 60., 0.05, 0.7}) {
                    const auto s = Motion::step({0.25, v}, 1, {r, z}, dt);
                    printf("%s[0.25,%.17g,1,%.17g,%.17g,%.17g,%.17g,%.17g]\n", first ? "" : ",", v, r, z, dt, s.x, s.v);
                    first = false;
                }
    puts("]");
}
