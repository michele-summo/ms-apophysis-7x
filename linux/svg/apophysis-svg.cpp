/*
  SVG images for the variation pre_dc_image: the little of lunasvg that the program needs, with names that Pascal can
  call. Built by linux/svg.sh into windows/svg/apophysis-svg.dll and linux/svg/libapophysis-svg.so.

  An image cannot make the program read other files: linux/svg.sh takes that away from lunasvg, which would follow the
  links of <image>. The pictures inside the SVG (data:) are drawn.

  This program is free software; you can redistribute it and/or modify it under the terms of the
  GNU General Public License as published by the Free Software Foundation; either version 2 of the
  License, or (at your option) any later version.
*/
#include "lunasvg.h"
#include <cstring>
#include <memory>

#ifdef _WIN32
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

#ifdef __linux__
// asked for by the library of C++ inside: without this one the system should be at least of 2023 (glibc 2.38)
extern "C" unsigned long old_strtoul(const char *, char **, int);
__asm__(".symver old_strtoul, strtoul@GLIBC_2.2.5");
extern "C" __attribute__((visibility("hidden"))) unsigned long __isoc23_strtoul(const char *s, char **end, int base) { return old_strtoul(s, end, base); }
#endif

// 1 if it can be drawn; the size is the one the SVG gives itself
API int apo_svg_size(const char *data, size_t size, double *width, double *height) {
  try {
    auto d = lunasvg::Document::loadFromData(data, size);
    if (!d) return 0;
    *width = d->width();
    *height = d->height();
    return *width > 0 && *height > 0;
  } catch (...) { return 0; }
}

// rows of width * 4 bytes, one after the other: red, green, blue, opacity, not multiplied with each other
API int apo_svg_draw(const char *data, size_t size, int width, int height, unsigned char *out) {
  try {
    auto d = lunasvg::Document::loadFromData(data, size);
    if (!d) return 0;
    auto b = d->renderToBitmap(width, height, 0);
    if (b.isNull() || b.width() != width || b.height() != height) return 0;
    b.convertToRGBA();
    for (int y = 0; y < height; y++) std::memcpy(out + size_t(y) * width * 4, b.data() + size_t(y) * b.stride(), size_t(width) * 4);
    return 1;
  } catch (...) { return 0; }
}
