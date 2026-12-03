#include <cstdio>
#include <cstring>

#include "my_application.h"

#ifndef FLUTTER_VERSION
#define FLUTTER_VERSION "0.0.0"
#endif

int main(int argc, char** argv) {
  if (argc == 2 && (std::strcmp(argv[1], "--version") == 0 ||
                    std::strcmp(argv[1], "-v") == 0)) {
    std::puts(FLUTTER_VERSION);
    return 0;
  }
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
