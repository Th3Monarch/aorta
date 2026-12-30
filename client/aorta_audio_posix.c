#include <stdint.h>
#include <string.h>

static int32_t g_muted = 0;
static int32_t g_deafened = 0;
static int32_t g_in_dev = -1;
static int32_t g_out_dev = -1;
static int32_t g_in_gain_pct = 100;
static int32_t g_out_vol_pct = 100;
static int32_t g_vad_thresh = 5;
static int32_t g_loopback = 0;

static int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

int32_t aorta_audio_start(void) {
    return 0;
}

void aorta_audio_stop(void) {
}

void aorta_audio_set_mute(int32_t muted) {
    g_muted = muted ? 1 : 0;
}

void aorta_audio_set_deafen(int32_t deafened) {
    g_deafened = deafened ? 1 : 0;
}

int32_t aorta_audio_poll_mic(uint8_t *dst, int32_t cap) {
    (void)dst;
    (void)cap;
    return 0;
}

int32_t aorta_audio_speaking_level(void) {
    return 0;
}

int32_t aorta_audio_push_remote(int64_t peer_id, const uint8_t *pcm, int32_t len) {
    (void)peer_id;
    (void)pcm;
    (void)len;
    return 0;
}

int32_t aorta_audio_input_count(void) {
    return 0;
}

int32_t aorta_audio_output_count(void) {
    return 0;
}

int32_t aorta_audio_input_name(int32_t idx, uint8_t *dst, int32_t cap) {
    (void)idx;
    (void)dst;
    (void)cap;
    return 0;
}

int32_t aorta_audio_output_name(int32_t idx, uint8_t *dst, int32_t cap) {
    (void)idx;
    (void)dst;
    (void)cap;
    return 0;
}

int32_t aorta_audio_set_devices(int32_t in_dev, int32_t out_dev) {
    g_in_dev = in_dev < 0 ? -1 : in_dev;
    g_out_dev = out_dev < 0 ? -1 : out_dev;
    return 0;
}

void aorta_audio_set_config(int32_t in_gain_pct, int32_t out_vol_pct, int32_t vad_thresh, int32_t loopback) {
    g_in_gain_pct = clamp_i32(in_gain_pct, 0, 200);
    g_out_vol_pct = clamp_i32(out_vol_pct, 0, 200);
    g_vad_thresh = clamp_i32(vad_thresh, 1, 40);
    g_loopback = loopback ? 1 : 0;
}

int32_t aorta_audio_start_test(void) {
    (void)g_muted;
    (void)g_deafened;
    (void)g_in_dev;
    (void)g_out_dev;
    (void)g_in_gain_pct;
    (void)g_out_vol_pct;
    (void)g_vad_thresh;
    (void)g_loopback;
    return 0;
}

void aorta_audio_stop_test(void) {
    g_loopback = 0;
}
