// 算 SHA-256、RSA 签名和核对，接系统的 OpenSSL 3（Ubuntu 自带的 libssl-dev）
#include "CLinux.h"
#include <openssl/evp.h>
#include <openssl/rsa.h>
#include <openssl/x509.h>
#include <stdlib.h>
#include <string.h>

void *hm_sha256_new(void) {
    EVP_MD_CTX *state = EVP_MD_CTX_new();
    EVP_DigestInit_ex(state, EVP_sha256(), NULL);
    return state;
}

void hm_sha256_add(void *state, const void *data, size_t size) { EVP_DigestUpdate(state, data, size); }

void hm_sha256_end(void *state, uint8_t out[32]) {
    // 在一份拷贝上收尾：和 CryptoKit 一样，收过尾还能接着加
    EVP_MD_CTX *copy = EVP_MD_CTX_new();
    EVP_MD_CTX_copy_ex(copy, state);
    EVP_DigestFinal_ex(copy, out, NULL);
    EVP_MD_CTX_free(copy);
}

void hm_sha256_free(void *state) { EVP_MD_CTX_free(state); }

void *hm_rsa_make(int bits) { return EVP_RSA_gen((unsigned)bits); }

void *hm_rsa_public(const uint8_t *der, size_t size) { return d2i_PublicKey(EVP_PKEY_RSA, NULL, &der, (long)size); }

uint8_t *hm_rsa_public_der(void *key, size_t *size) {
    int needed = i2d_PublicKey(key, NULL);
    *size = needed > 0 ? (size_t)needed : 0;
    if (needed <= 0) return NULL;
    uint8_t *der = malloc((size_t)needed), *end = der;
    i2d_PublicKey(key, &end);
    return der;
}

uint8_t *hm_rsa_sign(void *key, const uint8_t *data, size_t data_size, size_t *size) {
    EVP_MD_CTX *state = EVP_MD_CTX_new();
    uint8_t *signature = NULL;
    *size = 0;
    if (EVP_DigestSignInit(state, NULL, EVP_sha256(), NULL, key) == 1 && EVP_DigestSign(state, NULL, size, data, data_size) == 1) {
        signature = malloc(*size);
        if (EVP_DigestSign(state, signature, size, data, data_size) != 1) { free(signature); signature = NULL; *size = 0; }
    }
    EVP_MD_CTX_free(state);
    return signature;
}

int hm_rsa_verify(void *key, const uint8_t *data, size_t data_size, const uint8_t *signature, size_t size) {
    EVP_MD_CTX *state = EVP_MD_CTX_new();
    int right = EVP_DigestVerifyInit(state, NULL, EVP_sha256(), NULL, key) == 1 && EVP_DigestVerify(state, signature, size, data, data_size) == 1;
    EVP_MD_CTX_free(state);
    return right;
}

void hm_rsa_free(void *key) { EVP_PKEY_free(key); }
