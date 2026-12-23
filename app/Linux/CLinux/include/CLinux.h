// 只给在 Linux 上跑检查用，himind.app 里不编进去。Mac 上由系统框架做的几件吃处理器的事，在这里用 C 做：
// 读写图片（stb）、压缩解压、算哈希和 RSA 签名（系统的 OpenSSL 3）。Swift 那边的同名替身模块（ImageIO、CryptoKit……）接它。
#ifndef HIMIND_CLINUX_H
#define HIMIND_CLINUX_H
#include <stddef.h>
#include <stdint.h>

// 回来的内存都用 hm_free 还

/// PNG、JPEG、GIF（第一帧）、BMP → 每像素四个字节（红绿蓝、透明度，没有预乘），从左上角一行行往下；认不出是 NULL
uint8_t *hm_image_decode(const uint8_t *data, size_t size, int *width, int *height, int *has_alpha);
/// 只看多大，不解；认不出回 0
int hm_image_size(const uint8_t *data, size_t size, int *width, int *height);
uint8_t *hm_png_encode(const uint8_t *rgba, int width, int height, size_t *size);
uint8_t *hm_jpeg_encode(const uint8_t *rgba, int width, int height, int quality, size_t *size);
void hm_free(void *memory);

void hm_premultiply(uint8_t *rgba, size_t pixels);
void hm_unpremultiply(uint8_t *rgba, size_t pixels);
/// 把 source（预乘好的）画进 target 的一块地方：缩小按面积平均，盖在原来的上面。x、top、width、height 是目标里的像素，从左上角数。
/// channels 4 是红绿蓝加透明度，1 是灰度
void hm_draw(const uint8_t *source, int source_width, int source_height, uint8_t *target, int target_width, int target_height,
             size_t stride, int channels, double x, double top, double width, double height);
/// 填一块：replace 是 1 时直接换掉，不盖着混
void hm_fill(uint8_t *target, int target_width, int target_height, size_t stride, int channels, double x, double top, double width,
             double height, const uint8_t premultiplied[4], int replace);

/// 解开没有头的 deflate；放不下、坏了回 -1，成了回写了多少
int hm_inflate(const uint8_t *data, int size, uint8_t *out, int room);
/// 压成没有头的 deflate
uint8_t *hm_deflate(const uint8_t *data, int size, size_t *made);

void *hm_sha256_new(void);
void hm_sha256_add(void *state, const void *data, size_t size);
void hm_sha256_end(void *state, uint8_t out[32]);
void hm_sha256_free(void *state);

/// 一把 RSA 钥匙：现造的带私钥，从公钥（PKCS#1 DER）读的只能核对
void *hm_rsa_make(int bits);
void *hm_rsa_public(const uint8_t *der, size_t size);
uint8_t *hm_rsa_public_der(void *key, size_t *size);
/// PKCS#1 v1.5 + SHA-256
uint8_t *hm_rsa_sign(void *key, const uint8_t *data, size_t data_size, size_t *size);
int hm_rsa_verify(void *key, const uint8_t *data, size_t data_size, const uint8_t *signature, size_t size);
void hm_rsa_free(void *key);
#endif
