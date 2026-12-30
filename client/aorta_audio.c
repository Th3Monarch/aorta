#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <mmsystem.h>
#include <stdint.h>
#include <string.h>
#include <math.h>

#define AORTA_SAMPLE_RATE   16000
#define AORTA_FRAME_SAMPLES 320
#define AORTA_FRAME_BYTES   (AORTA_FRAME_SAMPLES * 2)
#define AORTA_MAX_PEERS     8
#define AORTA_PEER_RING     8
#define AORTA_CAP_RING      32
#define AORTA_NUM_IN_BUFS   4
#define AORTA_NUM_OUT_BUFS  6
#define AORTA_GATE_HANG     10
#define AORTA_LOOPBACK_ID   ((int64_t)-999)

typedef struct {
    int64_t peer_id;
    uint32_t last_tick;
    int head;
    int tail;
    int count;
    int16_t frames[AORTA_PEER_RING][AORTA_FRAME_SAMPLES];
} AortaPeerSlot;

static CRITICAL_SECTION g_cs;
static LONG g_cs_init = 0;
static volatile LONG g_running = 0;
static volatile LONG g_muted = 0;
static volatile LONG g_deafened = 0;
static volatile LONG g_speak_level = 0;
static volatile LONG g_in_dev = -1;
static volatile LONG g_out_dev = -1;
static volatile LONG g_in_gain_pct = 100;
static volatile LONG g_out_vol_pct = 100;
static volatile LONG g_vad_thresh = 5;
static volatile LONG g_loopback = 0;
static volatile LONG g_test_mode = 0;
static volatile LONG g_voice_active = 0;

static HWAVEIN g_hwi = NULL;
static HWAVEOUT g_hwo = NULL;
static HANDLE g_thread = NULL;
static HANDLE g_wake_ev = NULL;

static WAVEHDR g_in_hdrs[AORTA_NUM_IN_BUFS];
static int16_t g_in_pcm[AORTA_NUM_IN_BUFS][AORTA_FRAME_SAMPLES];
static WAVEHDR g_out_hdrs[AORTA_NUM_OUT_BUFS];
static int16_t g_out_pcm[AORTA_NUM_OUT_BUFS][AORTA_FRAME_SAMPLES];

static int g_cap_head = 0;
static int g_cap_tail = 0;
static int g_cap_count = 0;
static int16_t g_cap_ring[AORTA_CAP_RING][AORTA_FRAME_SAMPLES];
static int g_gate_hang = 0;

static AortaPeerSlot g_peers[AORTA_MAX_PEERS];

int32_t aorta_audio_push_remote(int64_t peer_id, const uint8_t *pcm, int32_t len);
void aorta_audio_stop(void);
int32_t aorta_audio_start(void);

static int32_t clamp_i32(int32_t v, int32_t lo, int32_t hi) {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}

static void ensure_cs(void) {
    if (InterlockedCompareExchange(&g_cs_init, 1, 0) == 0) {
        InitializeCriticalSection(&g_cs);
        InterlockedExchange(&g_cs_init, 2);
    } else {
        while (InterlockedCompareExchange(&g_cs_init, 2, 2) != 2) {
            Sleep(0);
        }
    }
}

static void CALLBACK aorta_wave_cb(HWAVEIN hwi, UINT msg, DWORD_PTR inst, DWORD_PTR p1, DWORD_PTR p2) {
    (void)hwi; (void)inst; (void)p1; (void)p2;
    if ((msg == WIM_DATA || msg == WOM_DONE) && g_wake_ev != NULL) {
        SetEvent(g_wake_ev);
    }
}

static int32_t compute_rms_level(const int16_t *pcm, int samples) {
    if (samples <= 0) return 0;
    double sum = 0.0;
    for (int i = 0; i < samples; i++) {
        double v = (double)pcm[i] / 32768.0;
        sum += v * v;
    }
    double rms = sqrt(sum / (double)samples);
    int32_t lvl = (int32_t)(rms * 280.0);
    return clamp_i32(lvl, 0, 100);
}

static void process_completed_input(void) {
    if (!g_hwi) return;
    LONG gain_pct = InterlockedCompareExchange(&g_in_gain_pct, 0, 0);
    LONG vad_thresh = InterlockedCompareExchange(&g_vad_thresh, 0, 0);
    LONG loopback = InterlockedCompareExchange(&g_loopback, 0, 0);
    LONG test_mode = InterlockedCompareExchange(&g_test_mode, 0, 0);
    LONG voice_active = InterlockedCompareExchange(&g_voice_active, 0, 0);
    if (vad_thresh < 1) vad_thresh = 1;
    if (vad_thresh > 40) vad_thresh = 40;

    for (int i = 0; i < AORTA_NUM_IN_BUFS; i++) {
        if ((g_in_hdrs[i].dwFlags & WHDR_DONE) == 0) continue;
        DWORD got = g_in_hdrs[i].dwBytesRecorded;
        if (got >= AORTA_FRAME_BYTES) {
            int16_t scaled[AORTA_FRAME_SAMPLES];
            for (int s = 0; s < AORTA_FRAME_SAMPLES; s++) {
                int32_t v = ((int32_t)g_in_pcm[i][s] * (int32_t)gain_pct) / 100;
                scaled[s] = (int16_t)clamp_i32(v, -32768, 32767);
            }
            int32_t lvl = compute_rms_level(scaled, AORTA_FRAME_SAMPLES);
            LONG muted = InterlockedCompareExchange(&g_muted, 0, 0);
            int allow_live = (test_mode != 0) || !muted;
            InterlockedExchange(&g_speak_level, allow_live ? lvl : 0);

            if (allow_live) {
                if (loopback != 0) {
                    aorta_audio_push_remote(AORTA_LOOPBACK_ID, (const uint8_t *)scaled, AORTA_FRAME_BYTES);
                }
                if (voice_active != 0 && !muted) {
                    if (lvl >= vad_thresh) {
                        g_gate_hang = AORTA_GATE_HANG;
                    } else if (g_gate_hang > 0) {
                        g_gate_hang--;
                    }
                    if (g_gate_hang > 0) {
                        EnterCriticalSection(&g_cs);
                        if (g_cap_count < AORTA_CAP_RING) {
                            memcpy(g_cap_ring[g_cap_head], scaled, AORTA_FRAME_BYTES);
                            g_cap_head = (g_cap_head + 1) % AORTA_CAP_RING;
                            g_cap_count++;
                        }
                        LeaveCriticalSection(&g_cs);
                    }
                }
            }
        }
        g_in_hdrs[i].dwBytesRecorded = 0;
        if (InterlockedCompareExchange(&g_running, 0, 0) != 0) {
            waveInAddBuffer(g_hwi, &g_in_hdrs[i], sizeof(WAVEHDR));
        }
    }
}

static void mix_and_submit_output(void) {
    if (!g_hwo) return;
    LONG deafened = InterlockedCompareExchange(&g_deafened, 0, 0);
    LONG test_mode = InterlockedCompareExchange(&g_test_mode, 0, 0);
    LONG out_vol_pct = InterlockedCompareExchange(&g_out_vol_pct, 0, 0);
    int allow_play = (!deafened) || (test_mode != 0);

    for (int i = 0; i < AORTA_NUM_OUT_BUFS; i++) {
        if ((g_out_hdrs[i].dwFlags & WHDR_DONE) == 0) continue;
        int32_t mix[AORTA_FRAME_SAMPLES];
        memset(mix, 0, sizeof(mix));
        if (allow_play) {
            EnterCriticalSection(&g_cs);
            for (int p = 0; p < AORTA_MAX_PEERS; p++) {
                if (g_peers[p].count > 0) {
                    int16_t *src = g_peers[p].frames[g_peers[p].tail];
                    for (int s = 0; s < AORTA_FRAME_SAMPLES; s++) {
                        mix[s] += (int32_t)src[s];
                    }
                    g_peers[p].tail = (g_peers[p].tail + 1) % AORTA_PEER_RING;
                    g_peers[p].count--;
                }
            }
            LeaveCriticalSection(&g_cs);
        } else {
            EnterCriticalSection(&g_cs);
            for (int p = 0; p < AORTA_MAX_PEERS; p++) {
                g_peers[p].head = 0;
                g_peers[p].tail = 0;
                g_peers[p].count = 0;
            }
            LeaveCriticalSection(&g_cs);
        }
        for (int s = 0; s < AORTA_FRAME_SAMPLES; s++) {
            int32_t v = (mix[s] * (int32_t)out_vol_pct) / 100;
            g_out_pcm[i][s] = (int16_t)clamp_i32(v, -32768, 32767);
        }
        if (InterlockedCompareExchange(&g_running, 0, 0) != 0) {
            waveOutWrite(g_hwo, &g_out_hdrs[i], sizeof(WAVEHDR));
        }
    }
}

static DWORD WINAPI aorta_audio_thread(LPVOID param) {
    (void)param;
    while (InterlockedCompareExchange(&g_running, 0, 0) != 0) {
        WaitForSingleObject(g_wake_ev, 20);
        if (InterlockedCompareExchange(&g_running, 0, 0) == 0) break;
        process_completed_input();
        mix_and_submit_output();
    }
    return 0;
}

static void stop_stream_internal(void) {
    ensure_cs();
    if (InterlockedExchange(&g_running, 0) == 0 && !g_hwi && !g_hwo && !g_thread) {
        return;
    }
    if (g_wake_ev) SetEvent(g_wake_ev);
    if (g_thread) {
        WaitForSingleObject(g_thread, 1500);
        CloseHandle(g_thread);
        g_thread = NULL;
    }
    if (g_hwi) {
        waveInStop(g_hwi);
        waveInReset(g_hwi);
        for (int i = 0; i < AORTA_NUM_IN_BUFS; i++) {
            if (g_in_hdrs[i].dwFlags & WHDR_PREPARED) {
                waveInUnprepareHeader(g_hwi, &g_in_hdrs[i], sizeof(WAVEHDR));
            }
        }
        waveInClose(g_hwi);
        g_hwi = NULL;
    }
    if (g_hwo) {
        waveOutReset(g_hwo);
        for (int i = 0; i < AORTA_NUM_OUT_BUFS; i++) {
            if (g_out_hdrs[i].dwFlags & WHDR_PREPARED) {
                waveOutUnprepareHeader(g_hwo, &g_out_hdrs[i], sizeof(WAVEHDR));
            }
        }
        waveOutClose(g_hwo);
        g_hwo = NULL;
    }
    if (g_wake_ev) {
        CloseHandle(g_wake_ev);
        g_wake_ev = NULL;
    }
    EnterCriticalSection(&g_cs);
    g_cap_head = 0;
    g_cap_tail = 0;
    g_cap_count = 0;
    g_gate_hang = 0;
    memset(g_peers, 0, sizeof(g_peers));
    LeaveCriticalSection(&g_cs);
    InterlockedExchange(&g_speak_level, 0);
}

void aorta_audio_stop(void) {
    InterlockedExchange(&g_voice_active, 0);
    if (InterlockedCompareExchange(&g_test_mode, 0, 0) == 0) {
        stop_stream_internal();
    }
}

static int32_t start_stream_internal(void) {
    ensure_cs();
    if (InterlockedCompareExchange(&g_running, 0, 0) != 0) {
        return g_hwi ? 2 : (g_hwo ? 1 : 0);
    }

    g_wake_ev = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (!g_wake_ev) return 0;

    WAVEFORMATEX wfx;
    memset(&wfx, 0, sizeof(wfx));
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = 1;
    wfx.nSamplesPerSec = AORTA_SAMPLE_RATE;
    wfx.wBitsPerSample = 16;
    wfx.nBlockAlign = 2;
    wfx.nAvgBytesPerSec = AORTA_SAMPLE_RATE * 2;

    memset(g_in_hdrs, 0, sizeof(g_in_hdrs));
    memset(g_out_hdrs, 0, sizeof(g_out_hdrs));
    memset(g_in_pcm, 0, sizeof(g_in_pcm));
    memset(g_out_pcm, 0, sizeof(g_out_pcm));

    int has_out = 0;
    int has_in = 0;
    LONG sel_out = InterlockedCompareExchange(&g_out_dev, 0, 0);
    LONG sel_in = InterlockedCompareExchange(&g_in_dev, 0, 0);
    UINT out_id = (sel_out >= 0) ? (UINT)sel_out : WAVE_MAPPER;
    UINT in_id = (sel_in >= 0) ? (UINT)sel_in : WAVE_MAPPER;

    MMRESULT res_out = waveOutOpen(&g_hwo, out_id, &wfx, (DWORD_PTR)aorta_wave_cb, 0, CALLBACK_FUNCTION);
    if (res_out != MMSYSERR_NOERROR && out_id != WAVE_MAPPER) {
        g_hwo = NULL;
        res_out = waveOutOpen(&g_hwo, WAVE_MAPPER, &wfx, (DWORD_PTR)aorta_wave_cb, 0, CALLBACK_FUNCTION);
    }
    if (res_out == MMSYSERR_NOERROR) {
        has_out = 1;
        for (int i = 0; i < AORTA_NUM_OUT_BUFS; i++) {
            g_out_hdrs[i].lpData = (LPSTR)g_out_pcm[i];
            g_out_hdrs[i].dwBufferLength = AORTA_FRAME_BYTES;
            waveOutPrepareHeader(g_hwo, &g_out_hdrs[i], sizeof(WAVEHDR));
            g_out_hdrs[i].dwFlags |= WHDR_DONE;
        }
    }

    MMRESULT res_in = waveInOpen(&g_hwi, in_id, &wfx, (DWORD_PTR)aorta_wave_cb, 0, CALLBACK_FUNCTION);
    if (res_in != MMSYSERR_NOERROR && in_id != WAVE_MAPPER) {
        g_hwi = NULL;
        res_in = waveInOpen(&g_hwi, WAVE_MAPPER, &wfx, (DWORD_PTR)aorta_wave_cb, 0, CALLBACK_FUNCTION);
    }
    if (res_in == MMSYSERR_NOERROR) {
        has_in = 1;
        for (int i = 0; i < AORTA_NUM_IN_BUFS; i++) {
            g_in_hdrs[i].lpData = (LPSTR)g_in_pcm[i];
            g_in_hdrs[i].dwBufferLength = AORTA_FRAME_BYTES;
            waveInPrepareHeader(g_hwi, &g_in_hdrs[i], sizeof(WAVEHDR));
        }
    }

    if (!has_out && !has_in) {
        CloseHandle(g_wake_ev);
        g_wake_ev = NULL;
        return 0;
    }

    InterlockedExchange(&g_running, 1);

    if (has_in) {
        for (int i = 0; i < AORTA_NUM_IN_BUFS; i++) {
            waveInAddBuffer(g_hwi, &g_in_hdrs[i], sizeof(WAVEHDR));
        }
        waveInStart(g_hwi);
    }

    if (has_out) {
        mix_and_submit_output();
    }

    g_thread = CreateThread(NULL, 0, aorta_audio_thread, NULL, 0, NULL);
    if (!g_thread) {
        stop_stream_internal();
        return 0;
    }

    return has_in ? 2 : 1;
}

int32_t aorta_audio_start(void) {
    InterlockedExchange(&g_voice_active, 1);
    return start_stream_internal();
}

int32_t aorta_audio_input_count(void) {
    return (int32_t)waveInGetNumDevs();
}

int32_t aorta_audio_output_count(void) {
    return (int32_t)waveOutGetNumDevs();
}

static int32_t utf16_to_utf8_copy(const WCHAR *src, uint8_t *dst, int32_t cap) {
    if (!src || !dst || cap <= 0) return 0;
    int n = WideCharToMultiByte(CP_UTF8, 0, src, -1, (LPSTR)dst, cap, NULL, NULL);
    if (n <= 1) return 0;
    return (int32_t)(n - 1);
}

int32_t aorta_audio_input_name(int32_t idx, uint8_t *dst, int32_t cap) {
    if (idx < 0 || !dst || cap <= 0) return 0;
    if ((UINT)idx >= waveInGetNumDevs()) return 0;
    WAVEINCAPSW caps;
    memset(&caps, 0, sizeof(caps));
    if (waveInGetDevCapsW((UINT_PTR)idx, &caps, sizeof(caps)) != MMSYSERR_NOERROR) {
        return 0;
    }
    return utf16_to_utf8_copy(caps.szPname, dst, cap);
}

int32_t aorta_audio_output_name(int32_t idx, uint8_t *dst, int32_t cap) {
    if (idx < 0 || !dst || cap <= 0) return 0;
    if ((UINT)idx >= waveOutGetNumDevs()) return 0;
    WAVEOUTCAPSW caps;
    memset(&caps, 0, sizeof(caps));
    if (waveOutGetDevCapsW((UINT_PTR)idx, &caps, sizeof(caps)) != MMSYSERR_NOERROR) {
        return 0;
    }
    return utf16_to_utf8_copy(caps.szPname, dst, cap);
}

int32_t aorta_audio_set_devices(int32_t in_dev, int32_t out_dev) {
    LONG prev_in = InterlockedExchange(&g_in_dev, (LONG)(in_dev < 0 ? -1 : in_dev));
    LONG prev_out = InterlockedExchange(&g_out_dev, (LONG)(out_dev < 0 ? -1 : out_dev));
    if (InterlockedCompareExchange(&g_running, 0, 0) != 0 && (prev_in != in_dev || prev_out != out_dev)) {
        stop_stream_internal();
        return start_stream_internal();
    }
    return InterlockedCompareExchange(&g_running, 0, 0) != 0 ? (g_hwi ? 2 : (g_hwo ? 1 : 0)) : 0;
}

void aorta_audio_set_config(int32_t in_gain_pct, int32_t out_vol_pct, int32_t vad_thresh, int32_t loopback) {
    InterlockedExchange(&g_in_gain_pct, (LONG)clamp_i32(in_gain_pct, 0, 200));
    InterlockedExchange(&g_out_vol_pct, (LONG)clamp_i32(out_vol_pct, 0, 200));
    InterlockedExchange(&g_vad_thresh, (LONG)clamp_i32(vad_thresh, 1, 40));
    InterlockedExchange(&g_loopback, loopback ? 1 : 0);
}

int32_t aorta_audio_start_test(void) {
    InterlockedExchange(&g_test_mode, 1);
    InterlockedExchange(&g_loopback, 1);
    int32_t mode = start_stream_internal();
    if (mode == 0) {
        InterlockedExchange(&g_test_mode, 0);
        InterlockedExchange(&g_loopback, 0);
    }
    return mode;
}

void aorta_audio_stop_test(void) {
    InterlockedExchange(&g_loopback, 0);
    InterlockedExchange(&g_test_mode, 0);
    if (InterlockedCompareExchange(&g_voice_active, 0, 0) == 0) {
        stop_stream_internal();
    } else if (InterlockedCompareExchange(&g_muted, 0, 0) != 0) {
        InterlockedExchange(&g_speak_level, 0);
    }
}

void aorta_audio_set_mute(int32_t muted) {
    InterlockedExchange(&g_muted, muted ? 1 : 0);
    if (muted && InterlockedCompareExchange(&g_test_mode, 0, 0) == 0) {
        InterlockedExchange(&g_speak_level, 0);
    }
}

void aorta_audio_set_deafen(int32_t deafened) {
    InterlockedExchange(&g_deafened, deafened ? 1 : 0);
}

int32_t aorta_audio_poll_mic(uint8_t *dst, int32_t cap) {
    if (!dst || cap < AORTA_FRAME_BYTES) return 0;
    ensure_cs();
    int32_t n = 0;
    EnterCriticalSection(&g_cs);
    if (g_cap_count > 0) {
        memcpy(dst, g_cap_ring[g_cap_tail], AORTA_FRAME_BYTES);
        g_cap_tail = (g_cap_tail + 1) % AORTA_CAP_RING;
        g_cap_count--;
        n = AORTA_FRAME_BYTES;
    }
    LeaveCriticalSection(&g_cs);
    return n;
}

int32_t aorta_audio_speaking_level(void) {
    return (int32_t)InterlockedCompareExchange(&g_speak_level, 0, 0);
}

int32_t aorta_audio_push_remote(int64_t peer_id, const uint8_t *pcm, int32_t len) {
    if (!pcm || len < AORTA_FRAME_BYTES) return 0;
    if (InterlockedCompareExchange(&g_running, 0, 0) == 0) return 0;
    if (InterlockedCompareExchange(&g_deafened, 0, 0) != 0 && peer_id != AORTA_LOOPBACK_ID) return 0;
    ensure_cs();
    DWORD now = GetTickCount();
    EnterCriticalSection(&g_cs);
    int slot = -1;
    int free_slot = -1;
    int oldest_slot = 0;
    DWORD oldest_age = 0;
    for (int i = 0; i < AORTA_MAX_PEERS; i++) {
        if (g_peers[i].peer_id == peer_id) {
            slot = i;
            break;
        }
        if (g_peers[i].peer_id == 0 && free_slot < 0) {
            free_slot = i;
        }
        DWORD age = now - g_peers[i].last_tick;
        if (age >= oldest_age) {
            oldest_age = age;
            oldest_slot = i;
        }
    }
    if (slot < 0) {
        slot = (free_slot >= 0) ? free_slot : oldest_slot;
        g_peers[slot].peer_id = peer_id;
        g_peers[slot].head = 0;
        g_peers[slot].tail = 0;
        g_peers[slot].count = 0;
    }
    g_peers[slot].last_tick = now;
    if (g_peers[slot].count >= AORTA_PEER_RING) {
        g_peers[slot].tail = (g_peers[slot].tail + 1) % AORTA_PEER_RING;
        g_peers[slot].count--;
    }
    memcpy(g_peers[slot].frames[g_peers[slot].head], pcm, AORTA_FRAME_BYTES);
    g_peers[slot].head = (g_peers[slot].head + 1) % AORTA_PEER_RING;
    g_peers[slot].count++;
    LeaveCriticalSection(&g_cs);
    return 1;
}
