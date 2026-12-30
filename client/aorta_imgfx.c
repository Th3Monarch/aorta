#include <stdint.h>
#include <stdlib.h>
#include <string.h>

static int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static uint8_t clamp_u8(float v) {
    if (v <= 0.0f) return 0u;
    if (v >= 255.0f) return 255u;
    return (uint8_t)(v + 0.5f);
}

static void box_blur_h(const uint8_t *src, uint8_t *dst, int32_t w, int32_t h, int32_t r) {
    int32_t div = 2 * r + 1;
    for (int32_t y = 0; y < h; y++) {
        const uint8_t *row_s = src + (size_t)y * (size_t)w * 4;
        uint8_t *row_d = dst + (size_t)y * (size_t)w * 4;
        int32_t sr = 0, sg = 0, sb = 0;
        for (int32_t i = -r; i <= r; i++) {
            int32_t ix = clamp_i32(i, 0, w - 1);
            const uint8_t *p = row_s + (size_t)ix * 4;
            sr += p[0]; sg += p[1]; sb += p[2];
        }
        for (int32_t x = 0; x < w; x++) {
            uint8_t *o = row_d + (size_t)x * 4;
            o[0] = (uint8_t)(sr / div);
            o[1] = (uint8_t)(sg / div);
            o[2] = (uint8_t)(sb / div);
            o[3] = 255u;
            int32_t sub_x = clamp_i32(x - r, 0, w - 1);
            int32_t add_x = clamp_i32(x + r + 1, 0, w - 1);
            const uint8_t *ps = row_s + (size_t)sub_x * 4;
            const uint8_t *pa = row_s + (size_t)add_x * 4;
            sr += (int32_t)pa[0] - (int32_t)ps[0];
            sg += (int32_t)pa[1] - (int32_t)ps[1];
            sb += (int32_t)pa[2] - (int32_t)ps[2];
        }
    }
}

static void box_blur_v(const uint8_t *src, uint8_t *dst, int32_t w, int32_t h, int32_t r) {
    int32_t div = 2 * r + 1;
    size_t stride = (size_t)w * 4;
    for (int32_t x = 0; x < w; x++) {
        size_t xoff = (size_t)x * 4;
        int32_t sr = 0, sg = 0, sb = 0;
        for (int32_t i = -r; i <= r; i++) {
            int32_t iy = clamp_i32(i, 0, h - 1);
            const uint8_t *p = src + (size_t)iy * stride + xoff;
            sr += p[0]; sg += p[1]; sb += p[2];
        }
        for (int32_t y = 0; y < h; y++) {
            uint8_t *o = dst + (size_t)y * stride + xoff;
            o[0] = (uint8_t)(sr / div);
            o[1] = (uint8_t)(sg / div);
            o[2] = (uint8_t)(sb / div);
            o[3] = 255u;
            int32_t sub_y = clamp_i32(y - r, 0, h - 1);
            int32_t add_y = clamp_i32(y + r + 1, 0, h - 1);
            const uint8_t *ps = src + (size_t)sub_y * stride + xoff;
            const uint8_t *pa = src + (size_t)add_y * stride + xoff;
            sr += (int32_t)pa[0] - (int32_t)ps[0];
            sg += (int32_t)pa[1] - (int32_t)ps[1];
            sb += (int32_t)pa[2] - (int32_t)ps[2];
        }
    }
}

int32_t aorta_imgfx_process(
    const uint8_t *src,
    uint8_t *dst,
    int32_t w,
    int32_t h,
    int32_t blur_radius,
    int32_t contrast_pct,
    int32_t brightness_pct,
    int32_t saturation_pct
) {
    if (!src || !dst || w <= 0 || h <= 0) return 0;
    size_t total_px = (size_t)w * (size_t)h;
    size_t total_bytes = total_px * 4;
    if (total_bytes / 4 != total_px) return 0;

    int32_t r = clamp_i32(blur_radius, 0, 24);
    int32_t c_pct = clamp_i32(contrast_pct, 50, 180);
    int32_t b_pct = clamp_i32(brightness_pct, 40, 150);
    int32_t s_pct = clamp_i32(saturation_pct, 0, 180);

    if (r > 0) {
        uint8_t *tmp = (uint8_t *)malloc(total_bytes);
        if (!tmp) return 0;
        int32_t r1 = (r + 1) / 2;
        if (r1 < 1) r1 = 1;
        box_blur_h(src, tmp, w, h, r1);
        box_blur_v(tmp, dst, w, h, r1);
        box_blur_h(dst, tmp, w, h, r1);
        box_blur_v(tmp, dst, w, h, r1);
        box_blur_h(dst, tmp, w, h, r1);
        box_blur_v(tmp, dst, w, h, r1);
        free(tmp);
    } else if (dst != src) {
        memcpy(dst, src, total_bytes);
    }

    if (c_pct != 100 || b_pct != 100 || s_pct != 100) {
        float c = (float)c_pct / 100.0f;
        float b = (float)b_pct / 100.0f;
        float s = (float)s_pct / 100.0f;
        for (size_t i = 0; i < total_bytes; i += 4) {
            float rf = (((float)dst[i] - 128.0f) * c + 128.0f) * b;
            float gf = (((float)dst[i + 1] - 128.0f) * c + 128.0f) * b;
            float bf = (((float)dst[i + 2] - 128.0f) * c + 128.0f) * b;
            if (s_pct != 100) {
                float luma = 0.2126f * rf + 0.7152f * gf + 0.0722f * bf;
                rf = luma + (rf - luma) * s;
                gf = luma + (gf - luma) * s;
                bf = luma + (bf - luma) * s;
            }
            dst[i] = clamp_u8(rf);
            dst[i + 1] = clamp_u8(gf);
            dst[i + 2] = clamp_u8(bf);
            dst[i + 3] = 255u;
        }
    } else {
        for (size_t i = 3; i < total_bytes; i += 4) {
            dst[i] = 255u;
        }
    }
    return 1;
}
