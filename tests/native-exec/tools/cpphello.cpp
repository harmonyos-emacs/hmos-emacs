// Bundled-ELF C++ runtime test: formatting, exceptions and the STL.

// Copyright (C) 2026 Free Software Foundation, Inc.
// GPLv3 or later.

#include <cstdio>
#include <string>
#include <vector>
#include <stdexcept>

int main()
{
  std::vector<std::string> v{"alpha", "中文", "gamma"};
  std::string joined;
  for (const auto &s : v) {
    if (!joined.empty()) joined += ",";
    joined += s;
  }
  try {
    throw std::runtime_error("caught-ok");
  } catch (const std::exception &e) {
    std::printf("cpp-hello joined=%s exc=%s\n", joined.c_str(), e.what());
  }
  return 0;
}
