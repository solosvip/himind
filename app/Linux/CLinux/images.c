// 读写图片和画图。stb 是公有领域的单文件小库，不放进仓库：工具/跑Swift测试.py 备料 照写死的版本和校验值取到 .build/himind-linux/stb/
#include "CLinux.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define STBI_NO_STDIO
#define STBI_NO_HDR
#define STBI_NO_LINEAR
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"
#define STBI_WRITE_NO_STDIO
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

void hm_free(void *memory) { free(memory); }

uint8_t *hm_image_decode(const uint8_t *data, size_t size, int *width, int *height, int *has_alpha) {
    int channels = 0;
    uint8_t *pixels = stbi_load_from_memory(data, (int)size, width, height, &channels, 4);
    if (has_alpha) *has_alpha = channels == 2 || channels == 4;
    return pixels;
}

int hm_image_size(const uint8_t *data, size_t size, int *width, int *height) {
    int channels = 0;
    return stbi_info_from_memory(data, (int)size, width, height, &channels);
}

typedef struct { uint8_t *bytes; size_t size, room; } hm_growing;

static void hm_append(void *context, void *data, int size) {
    hm_growing *all = context;
    if (all->size + (size_t)size > all->room) {
        all->room = (all->size + (size_t)size) * 2;
        all->bytes = realloc(all->bytes, all->room);
    }
    memcpy(all->bytes + all->size, data, (size_t)size);
    all->size += (size_t)size;
}

uint8_t *hm_png_encode(const uint8_t *rgba, int width, int height, size_t *size) {
    hm_growing all = {0};
    stbi_write_png_to_func(hm_append, &all, width, height, 4, rgba, width * 4);
    *size = all.size;
    return all.bytes;
}

uint8_t *hm_jpeg_encode(const uint8_t *rgba, int width, int height, int quality, size_t *size) {
    hm_growing all = {0};
    stbi_write_jpg_to_func(hm_append, &all, width, height, 4, rgba, quality);
    *size = all.size;
    return all.bytes;
}

int hm_inflate(const uint8_t *data, int size, uint8_t *out, int room) {
    return stbi_zlib_decode_noheader_buffer((char *)out, room, (const char *)data, size);
}

uint8_t *hm_deflate(const uint8_t *data, int size, size_t *made) {
    int whole = 0;
    // stb 压出来带两个字节的头、四个字节的尾，去掉就是没有头的 deflate
    uint8_t *packed = stbi_zlib_compress((unsigned char *)data, size, &whole, 8);
    if (!packed || whole < 6) { free(packed); *made = 0; return NULL; }
    *made = (size_t)whole - 6;
    memmove(packed, packed + 2, *made);
    return packed;
}

void hm_premultiply(uint8_t *rgba, size_t pixels) {
    for (size_t i = 0; i < pixels; i++, rgba += 4) {
        unsigned alpha = rgba[3];
        if (alpha == 255) continue;
        for (int c = 0; c < 3; c++) rgba[c] = (uint8_t)((rgba[c] * alpha + 127) / 255);
    }
}

void hm_unpremultiply(uint8_t *rgba, size_t pixels) {
    for (size_t i = 0; i < pixels; i++, rgba += 4) {
        unsigned alpha = rgba[3];
        if (alpha == 0 || alpha == 255) continue;
        for (int c = 0; c < 3; c++) {
            unsigned whole = (rgba[c] * 255u + alpha / 2) / alpha;
            rgba[c] = (uint8_t)(whole > 255 ? 255 : whole);
        }
    }
}

static double hm_clamp(double value, double low, double high) { return value < low ? low : value > high ? high : value; }

static void hm_blend(uint8_t *to, int channels, const double color[4]) {
    double left = 1 - color[3] / 255;
    if (channels == 1) {
        double gray = 0.299 * color[0] + 0.587 * color[1] + 0.114 * color[2];
        to[0] = (uint8_t)hm_clamp(gray + to[0] * left + 0.5, 0, 255);
        return;
    }
    for (int c = 0; c < 4; c++) to[c] = (uint8_t)hm_clamp(color[c] + to[c] * left + 0.5, 0, 255);
}

void hm_draw(const uint8_t *source, int source_width, int source_height, uint8_t *target, int target_width, int target_height,
             size_t stride, int channels, double x, double top, double width, double height) {
    if (width <= 0 || height <= 0) return;
    int from_x = (int)hm_clamp(floor(x + 0.5), 0, target_width), to_x = (int)hm_clamp(ceil(x + width - 0.5), 0, target_width);
    int from_y = (int)hm_clamp(floor(top + 0.5), 0, target_height), to_y = (int)hm_clamp(ceil(top + height - 0.5), 0, target_height);
    double wide = source_width / width, tall = source_height / height;
    for (int row = from_y; row < to_y; row++) {
        double y0 = hm_clamp((row - top) * tall, 0, source_height), y1 = hm_clamp((row + 1 - top) * tall, 0, source_height);
        if (y1 <= y0) continue;
        uint8_t *to = target + (size_t)row * stride + (size_t)from_x * (size_t)channels;
        for (int column = from_x; column < to_x; column++, to += channels) {
            double x0 = hm_clamp((column - x) * wide, 0, source_width), x1 = hm_clamp((column + 1 - x) * wide, 0, source_width);
            if (x1 <= x0) continue;
            double sum[4] = {0}, weight = 0;
            for (int sy = (int)y0; sy < source_height && sy < y1; sy++) {
                double part = (sy + 1 < y1 ? sy + 1 : y1) - (sy > y0 ? sy : y0);
                const uint8_t *pixel = source + ((size_t)sy * (size_t)source_width + (size_t)x0) * 4;
                for (int sx = (int)x0; sx < source_width && sx < x1; sx++, pixel += 4) {
                    double w = part * ((sx + 1 < x1 ? sx + 1 : x1) - (sx > x0 ? sx : x0));
                    for (int c = 0; c < 4; c++) sum[c] += pixel[c] * w;
                    weight += w;
                }
            }
            for (int c = 0; c < 4; c++) sum[c] /= weight;
            hm_blend(to, channels, sum);
        }
    }
}

void hm_fill(uint8_t *target, int target_width, int target_height, size_t stride, int channels, double x, double top, double width,
             double height, const uint8_t premultiplied[4], int replace) {
    int from_x = (int)hm_clamp(floor(x + 0.5), 0, target_width), to_x = (int)hm_clamp(floor(x + width + 0.5), 0, target_width);
    int from_y = (int)hm_clamp(floor(top + 0.5), 0, target_height), to_y = (int)hm_clamp(floor(top + height + 0.5), 0, target_height);
    double color[4] = {premultiplied[0], premultiplied[1], premultiplied[2], premultiplied[3]};
    for (int row = from_y; row < to_y; row++) {
        uint8_t *to = target + (size_t)row * stride + (size_t)from_x * (size_t)channels;
        for (int column = from_x; column < to_x; column++, to += channels) {
            if (replace) memset(to, 0, (size_t)channels);
            hm_blend(to, channels, color);
        }
    }
}
