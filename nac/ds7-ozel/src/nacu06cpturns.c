/*
 * nacu06cpturns.c - CarPlay iAP2 Route Guidance -> /tmp/nacu06-turns bridge
 *
 * Targets ipod-player on PSA/DS NAC Wave 4 (ARMv7 / glibc).
 * Hooks iAP_register_comm_ops() from libiap.so via LD_PRELOAD, activating
 * only when program_invocation_short_name == "ipod-player".
 *
 * Verified live iAP2 PIDs (DS7 2018 / NAC 44.07.33.32 / iOS CarPlay):
 *   0x5201 RouteGuidanceUpdate:
 *     pid 1  = RouteGuidanceState (0=none, 3=loading, 6=active; 1,3,4,5,6=active)
 *     pid 4  = DestinationName
 *     pid 5  = EstimatedTimeOfArrival (uint64 Unix seconds)
 *     pid 6  = TimeRemaining (uint64 seconds)
 *     pid 7  = DistanceRemaining (uint32 m)
 *     pid 10 = DistanceRemainingToNextManeuver (uint32 m)
 *     pid 13 = Active maneuver index list (uint16[])
 *   0x5202 RouteGuidanceManeuverUpdate:
 *     pid 1  = Maneuver index (uint16)
 *     pid 2  = ManeuverDescription (UTF-8)
 *     pid 3  = ManeuverType (uint8/uint16)
 *     pid 4  = AfterManeuverRoadName (UTF-8)
 *     pid 5  = DistanceBetweenManeuvers (uint32 m)
 *     pid 11 = ExitAngle (uint16 deg)
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#ifndef NACU_TMP_DIR
#define NACU_TMP_DIR "/tmp"
#endif

#define LOG_PATH      NACU_TMP_DIR "/nacu06-cp-turns.log"
#define MODE_PATH     NACU_TMP_DIR "/nacu06-cp-turns.mode"
#define TURNS_PATH    NACU_TMP_DIR "/nacu06-turns"
#define TURNS_TMP     NACU_TMP_DIR "/nacu06-turns.new"
#define LOG_MAX       (256 * 1024)
#define PKT_MAX       4096
#define MAX_MANEUVERS 16

enum cp_mode {
    MODE_OFF = 0,
    MODE_PROBE = 1,
    MODE_ACTIVE = 2
};

typedef struct {
    void *ctx;
    int (*write_fn)(const uint8_t *buf, size_t len);
    int (*read_fn)(uint8_t **out_buf, size_t *out_len, int timeout_ms);
    void (*log_fn)(int lvl, const char *msg);
    void (*event_fn)(int ev, ...);
    int transport_type;
} iap_comm_ops_t;

typedef struct {
    int valid;
    uint16_t mtype;
    uint32_t dist_between_m;
    char road[64];
    char desc[64];
} cp_maneuver_t;

static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER;
static int g_is_ipod_player = 0;
static int g_log_fd = -1;
static long g_log_bytes = 0;

static iap_comm_ops_t g_wrapped_ops;
static int (*g_real_write)(const uint8_t *buf, size_t len) = NULL;
static int (*g_real_read)(uint8_t **out_buf, size_t *out_len, int timeout_ms) = NULL;
static void (*g_real_register_comm_ops)(iap_comm_ops_t *ops) = NULL;

/* iAP2 Link Layer & Route Guidance session state */
static uint8_t g_ctrl_sess_id = 0x0a;
static uint8_t g_last_tx_seq = 0;
static uint8_t g_last_rx_seq = 0;
static uint8_t g_tx_seq_offset = 0;
static int g_patched_id = 0;
static int g_disable_rg_id = 0;
static int g_rg_started = 0;
static int g_np_started = 0;

/* Current guidance state -> /tmp/nacu06-turns */
static long g_turns_seq = 1;
static int g_turns_active = 0;
static int g_widget_visible = 0;
static uint32_t g_cur_dist_m = 0;
static int g_have_cur_dist = 0;
static uint32_t g_dest_m = 0;
static int g_have_dest_m = 0;
static int g_eta_hour = 0;
static int g_eta_min = 0;
static int g_have_eta = 0;
static uint16_t g_active_m_idx = 0;
static cp_maneuver_t g_maneuvers[MAX_MANEUVERS];

static enum cp_mode read_mode(void) {
    int fd = open(MODE_PATH, O_RDONLY);
    if (fd < 0) return MODE_ACTIVE;
    char buf[32];
    ssize_t n = read(fd, buf, sizeof(buf) - 1);
    close(fd);
    if (n <= 0) return MODE_ACTIVE;
    buf[n] = '\0';
    if (strncmp(buf, "off", 3) == 0) return MODE_OFF;
    if (strncmp(buf, "probe", 5) == 0) return MODE_PROBE;
    return MODE_ACTIVE;
}

static void log_write(const char *s, int n) {
    if (!g_is_ipod_player || n <= 0) return;
    if (g_log_fd < 0) {
        g_log_fd = open(LOG_PATH, O_WRONLY | O_CREAT | O_APPEND, 0644);
        if (g_log_fd >= 0) fchmod(g_log_fd, 0644);
    }
    if (g_log_fd < 0 || g_log_bytes >= LOG_MAX) return;
    ssize_t w = write(g_log_fd, s, (size_t)n);
    if (w > 0) g_log_bytes += (long)w;
}

static void log_fmt(const char *tag, const uint8_t *p, size_t n) {
    char line[1200];
    int k = snprintf(line, sizeof(line), "%s n=%zu ", tag, n);
    if (k < 0) return;
    for (size_t i = 0; i < n && (size_t)k + 4 < sizeof(line); i++) {
        k += snprintf(line + k, sizeof(line) - (size_t)k, "%02x", p[i]);
    }
    if ((size_t)k + 1 < sizeof(line)) line[k++] = '\n';
    log_write(line, k);
}

static uint16_t rd_be16(const uint8_t *p) {
    return (uint16_t)(((uint16_t)p[0] << 8) | p[1]);
}

static uint32_t rd_be32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8) | (uint32_t)p[3];
}

static void wr_be16(uint8_t *p, uint16_t v) {
    p[0] = (uint8_t)(v >> 8);
    p[1] = (uint8_t)(v & 0xff);
}

static uint8_t iap2_cksum(const uint8_t *p, size_t n) {
    uint8_t sum = 0;
    for (size_t i = 0; i < n; i++) sum = (uint8_t)(sum + p[i]);
    return (uint8_t)(-sum);
}

static int iap2_link_valid(const uint8_t *b, size_t len) {
    if (len < 9 || b[0] != 0xff || b[1] != 0x5a) return 0;
    uint8_t sum = 0;
    for (int i = 0; i < 9; i++) sum = (uint8_t)(sum + b[i]);
    if (sum != 0) return 0;
    uint16_t plen = rd_be16(b + 2);
    if (plen < 9 || plen > len) return 0;
    return 1;
}

static void iap2_link_reseal(uint8_t *b, size_t pkt_len) {
    wr_be16(b + 2, (uint16_t)pkt_len);
    b[8] = iap2_cksum(b, 8);
    if (pkt_len > 10) {
        b[pkt_len - 1] = iap2_cksum(b + 9, pkt_len - 10);
    }
}

/*
 * Map iAP2 ManeuverType (0..53) to DS7 CIROCCO dway (1..15)
 * Verified DS7 dway codes (kadran-donus-karti.md):
 *   1-4 right, 5-7 slight right, 8 straight, 9-11 slight left, 12-15 left
 */
static int map_maneuver_to_dway(uint16_t mtype) {
    switch (mtype) {
        case 0:  /* NoTurn */
        case 3:  /* StraightAhead */
        case 11: /* FollowRoad / Proceed */
        case 16: /* EnterFerry */
        case 17: /* ExitFerry */
        case 27: /* EnterHighway */
        case 28: /* ExitHighway */
        case 44: /* Arrive */
        case 45: /* StartRoute */
            return 8;

        case 1:  /* LeftTurn */
        case 12: /* MergeLeft / Left */
        case 18: /* ChangeFerryLeft */
        case 20: /* KeepLeft */
        case 22: /* ExitLeft */
        case 35: /* ContinueLeft */
            return 12;

        case 4:  /* SlightLeftTurn */
        case 6:  /* LeftFork */
        case 29: /* EnterHighwayLeft */
        case 31: /* ExitHighwayLeft */
        case 47: /* BearLeft */
            return 10;

        case 7:  /* SharpLeftTurn */
        case 9:  /* UTurnLeft */
        case 14: /* RoundaboutLeft */
        case 33: /* UTurnWhenPossibleLeft */
        case 38: /* RoundaboutExitLeft */
            return 14;

        case 2:  /* RightTurn */
        case 13: /* MergeRight / Right */
        case 19: /* ChangeFerryRight */
        case 21: /* KeepRight */
        case 23: /* ExitRight */
        case 36: /* ContinueRight */
            return 4;

        case 5:  /* SlightRightTurn */
        case 15: /* RightFork */
        case 30: /* EnterHighwayRight */
        case 32: /* ExitHighwayRight */
        case 48: /* BearRight */
            return 6;

        case 8:  /* SharpRightTurn */
        case 10: /* UTurnRight */
        case 25: /* RoundaboutRight */
        case 34: /* UTurnWhenPossibleRight */
        case 39: /* RoundaboutExitRight */
            return 2;

        default:
            return 8;
    }
}

static void sanitize_street(char *dst, size_t dst_sz, const uint8_t *src, size_t src_len) {
    size_t j = 0;
    for (size_t i = 0; i < src_len && j + 1 < dst_sz && j < 58; i++) {
        uint8_t c = src[i];
        if (c == '\0') break;
        if (c == '\n' || c == '\r') c = ' ';
        dst[j++] = (char)c;
    }
    dst[j] = '\0';
}

static int extract_roundabout_exit(const char *desc) {
    if (!desc || !*desc) return 0;
    for (size_t i = 0; desc[i] != '\0'; i++) {
        if (desc[i] >= '1' && desc[i] <= '9' && (i == 0 || desc[i - 1] == ' ')) {
            const char *after = &desc[i + 1];
            if (strncmp(after, ". ç", 4) == 0 || strncmp(after, ". c", 3) == 0 ||
                strncmp(after, ". Ç", 4) == 0 || strncmp(after, ". C", 3) == 0 ||
                strncmp(after, "st exit", 7) == 0 || strncmp(after, "nd exit", 7) == 0 ||
                strncmp(after, "rd exit", 7) == 0 || strncmp(after, "th exit", 7) == 0) {
                return desc[i] - '0';
            }
        }
    }
    return 0;
}

static void write_turns_file(int active, int dway, uint32_t dist_m, int dexit, const char *street) {
    char buf[384];
    int n = 0;
    g_turns_seq++;
    if (!active) {
        n = snprintf(buf, sizeof(buf), "seq %ld\nstatus 1\ndexit 0\ndest none\neta none\nsend\n", g_turns_seq);
    } else {
        int pos = snprintf(buf, sizeof(buf),
                           "seq %ld\nstatus 0\ndvis 0\ndbar 0\ndway %d\nddist %u\ndexit %d\ndstreet %s\n",
                           g_turns_seq, dway, (unsigned)dist_m, dexit, street ? street : "");
        if (pos <= 0 || (size_t)pos >= sizeof(buf)) return;
        if (g_have_dest_m && g_dest_m <= 20000000u) {
            int k = snprintf(buf + pos, sizeof(buf) - (size_t)pos,
                             "dest %u\nflagicon 0\n", (unsigned)g_dest_m);
            if (k <= 0 || (size_t)(pos + k) >= sizeof(buf)) return;
            pos += k;
        }
        if (g_have_eta && g_eta_hour >= 0 && g_eta_hour <= 23 && g_eta_min >= 0 && g_eta_min <= 59) {
            int k = snprintf(buf + pos, sizeof(buf) - (size_t)pos,
                             "eta %d %d\netaicon 0\n", g_eta_hour, g_eta_min);
            if (k <= 0 || (size_t)(pos + k) >= sizeof(buf)) return;
            pos += k;
        }
        int k = snprintf(buf + pos, sizeof(buf) - (size_t)pos, "send\n");
        if (k <= 0 || (size_t)(pos + k) >= sizeof(buf)) return;
        n = pos + k;
    }
    if (n <= 0 || (size_t)n >= sizeof(buf)) return;
    int fd = open(TURNS_TMP, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return;
    fchmod(fd, 0644);
    ssize_t w = write(fd, buf, (size_t)n);
    close(fd);
    if (w == n) {
        rename(TURNS_TMP, TURNS_PATH);
        g_widget_visible = active ? 1 : 0;
    } else {
        unlink(TURNS_TMP);
    }
}

static void reset_guidance_state(void) {
    g_turns_active = 0;
    g_have_cur_dist = 0;
    g_cur_dist_m = 0;
    g_have_dest_m = 0;
    g_dest_m = 0;
    g_have_eta = 0;
    g_eta_hour = 0;
    g_eta_min = 0;
    g_active_m_idx = 0;
    memset(g_maneuvers, 0, sizeof(g_maneuvers));
}

static void publish_current_guidance(void) {
    if (!g_turns_active) {
        if (g_widget_visible) write_turns_file(0, 0, 0, 0, "");
        return;
    }
    uint16_t idx = g_active_m_idx;
    if (idx >= MAX_MANEUVERS || !g_maneuvers[idx].valid) return;

    const cp_maneuver_t *m = &g_maneuvers[idx];
    uint32_t dist = g_have_cur_dist ? g_cur_dist_m : m->dist_between_m;
    const char *street = (m->road[0] != '\0') ? m->road : m->desc;
    int dexit = (m->road[0] != '\0') ? extract_roundabout_exit(m->desc) : 0;
    int dway = map_maneuver_to_dway(m->mtype);
    write_turns_file(1, dway, dist, dexit, street);
}

static int u16_list_has(const uint8_t *p, size_t len, uint16_t id) {
    for (size_t i = 0; i + 1 < len; i += 2) {
        if (rd_be16(p + i) == id) return 1;
    }
    return 0;
}

static size_t append_tlv(uint8_t *dst, size_t cap, uint16_t pid, const uint8_t *val, size_t vlen) {
    size_t tlen = 4 + vlen;
    if (tlen > cap) return 0;
    wr_be16(dst, (uint16_t)tlen);
    wr_be16(dst + 2, pid);
    if (vlen > 0 && val) memcpy(dst + 4, val, vlen);
    return tlen;
}

static size_t build_rg_display_component(uint8_t *dst, size_t cap) {
    uint8_t sub[160];
    size_t slen = 0;
    uint8_t be0[2] = {0, 0};
    uint8_t be60[2] = {0, 60};
    uint8_t be2[2] = {0, 2};
    const char *name = "Cluster";

    slen += append_tlv(sub + slen, sizeof(sub) - slen, 0, be0, 2);
    slen += append_tlv(sub + slen, sizeof(sub) - slen, 1, (const uint8_t *)name, strlen(name) + 1);
    slen += append_tlv(sub + slen, sizeof(sub) - slen, 2, be60, 2);
    slen += append_tlv(sub + slen, sizeof(sub) - slen, 3, be60, 2);
    slen += append_tlv(sub + slen, sizeof(sub) - slen, 4, be60, 2);
    slen += append_tlv(sub + slen, sizeof(sub) - slen, 5, be60, 2);
    slen += append_tlv(sub + slen, sizeof(sub) - slen, 6, be2, 2);

    return append_tlv(dst, cap, 30, sub, slen);
}

static size_t patch_identification_pkt(const uint8_t *in_pkt, size_t in_len, uint8_t *out_pkt, size_t out_cap) {
    if (in_len < 16 || in_len + 160 > out_cap) return 0;
    uint16_t link_len = rd_be16(in_pkt + 2);
    if (link_len < 16 || link_len > in_len) return 0;
    const uint8_t *ctrl = in_pkt + 9;
    size_t ctrl_len = (size_t)link_len - 10;
    if (ctrl_len < 6 || ctrl[0] != 0x40 || ctrl[1] != 0x40) return 0;
    uint16_t msg_len = rd_be16(ctrl + 2);
    uint16_t msg_id = rd_be16(ctrl + 4);
    if (msg_id != 0x1d01 || msg_len > ctrl_len || msg_len < 6) return 0;

    memcpy(out_pkt, in_pkt, 9);
    uint8_t *out_ctrl = out_pkt + 9;
    memcpy(out_ctrl, ctrl, 6);
    size_t oc = 6;
    int has_rg_comp = 0;

    size_t off = 6;
    while (off + 4 <= msg_len) {
        uint16_t plen = rd_be16(ctrl + off);
        uint16_t pid = rd_be16(ctrl + off + 2);
        if (plen < 4 || off + plen > msg_len) return 0;
        const uint8_t *pval = ctrl + off + 4;
        size_t vlen = (size_t)plen - 4;

        if (pid == 6) {
            uint8_t tmp[256];
            if (vlen + 8 > sizeof(tmp)) return 0;
            memcpy(tmp, pval, vlen);
            size_t nv = vlen;
            if (!u16_list_has(tmp, nv, 0x5000)) { wr_be16(tmp + nv, 0x5000); nv += 2; }
            if (!u16_list_has(tmp, nv, 0x5002)) { wr_be16(tmp + nv, 0x5002); nv += 2; }
            if (!u16_list_has(tmp, nv, 0x5200)) { wr_be16(tmp + nv, 0x5200); nv += 2; }
            if (!u16_list_has(tmp, nv, 0x5203)) { wr_be16(tmp + nv, 0x5203); nv += 2; }
            size_t added = append_tlv(out_ctrl + oc, out_cap - 10 - oc, pid, tmp, nv);
            if (!added) return 0;
            oc += added;
        } else if (pid == 7) {
            uint8_t tmp[256];
            if (vlen + 6 > sizeof(tmp)) return 0;
            memcpy(tmp, pval, vlen);
            size_t nv = vlen;
            if (!u16_list_has(tmp, nv, 0x5001)) { wr_be16(tmp + nv, 0x5001); nv += 2; }
            if (!u16_list_has(tmp, nv, 0x5201)) { wr_be16(tmp + nv, 0x5201); nv += 2; }
            if (!u16_list_has(tmp, nv, 0x5202)) { wr_be16(tmp + nv, 0x5202); nv += 2; }
            size_t added = append_tlv(out_ctrl + oc, out_cap - 10 - oc, pid, tmp, nv);
            if (!added) return 0;
            oc += added;
        } else {
            if (pid == 30) has_rg_comp = 1;
            size_t added = append_tlv(out_ctrl + oc, out_cap - 10 - oc, pid, pval, vlen);
            if (!added) return 0;
            oc += added;
        }
        off += plen;
    }

    if (!has_rg_comp) {
        size_t added = build_rg_display_component(out_ctrl + oc, out_cap - 10 - oc);
        if (!added) return 0;
        oc += added;
    }

    wr_be16(out_ctrl + 2, (uint16_t)oc);
    size_t new_pkt_len = 9 + oc + 1;
    iap2_link_reseal(out_pkt, new_pkt_len);
    return new_pkt_len;
}

static int inject_ctrl_msg(uint16_t msg_id, const uint8_t *payload, size_t plen,
                           int *flag_ptr, const char *tag) {
    uint8_t pkt[256];
    int (*write_fn)(const uint8_t *, size_t);
    size_t mlen = 6 + plen;
    size_t pkt_len = 9 + mlen + 1;
    if (pkt_len > sizeof(pkt)) return -1;

    pthread_mutex_lock(&g_mu);
    if (!g_real_write || *flag_ptr) {
        pthread_mutex_unlock(&g_mu);
        return 0;
    }
    write_fn = g_real_write;
    uint8_t seq = (uint8_t)(g_last_tx_seq + g_tx_seq_offset + 1);
    pkt[0] = 0xff;
    pkt[1] = 0x5a;
    pkt[4] = 0x40;
    pkt[5] = seq;
    pkt[6] = g_last_rx_seq;
    pkt[7] = g_ctrl_sess_id;
    pkt[9]  = 0x40;
    pkt[10] = 0x40;
    wr_be16(pkt + 11, (uint16_t)mlen);
    wr_be16(pkt + 13, msg_id);
    if (plen > 0 && payload) memcpy(pkt + 15, payload, plen);
    iap2_link_reseal(pkt, pkt_len);
    g_tx_seq_offset = (uint8_t)(g_tx_seq_offset + 1);
    *flag_ptr = 1;
    pthread_mutex_unlock(&g_mu);

    int rc = write_fn(pkt, pkt_len);
    pthread_mutex_lock(&g_mu);
    if (rc > 0) {
        log_fmt(tag, pkt, pkt_len);
    } else {
        g_tx_seq_offset = (uint8_t)(g_tx_seq_offset - 1);
        *flag_ptr = 0;
        log_fmt("TX-INJ-FAIL", pkt, pkt_len);
    }
    pthread_mutex_unlock(&g_mu);
    return rc;
}

static size_t append_attr_group(uint8_t *dst, size_t cap, uint16_t outer_pid,
                                const uint16_t *attrs, size_t count) {
    uint8_t sub[128];
    size_t slen = 0;
    for (size_t i = 0; i < count; i++) {
        slen += append_tlv(sub + slen, sizeof(sub) - slen, attrs[i], NULL, 0);
    }
    return append_tlv(dst, cap, outer_pid, sub, slen);
}

static void send_start_route_guidance(void) {
    inject_ctrl_msg(0x5200, NULL, 0, &g_rg_started, "TX-INJ 0x5200");
}

static void send_start_now_playing(void) {
    static const uint16_t media_attrs[] = { 0, 1, 4, 6, 12, 16, 18, 7, 26 };
    static const uint16_t pb_attrs[] = { 0, 1, 2, 3, 5, 6, 7, 8, 16, 14, 15, 13, 12 };
    uint8_t payload[160];
    size_t plen = 0;
    plen += append_attr_group(payload + plen, sizeof(payload) - plen, 0,
                              media_attrs, sizeof(media_attrs) / sizeof(media_attrs[0]));
    plen += append_attr_group(payload + plen, sizeof(payload) - plen, 1,
                              pb_attrs, sizeof(pb_attrs) / sizeof(pb_attrs[0]));
    inject_ctrl_msg(0x5000, payload, plen, &g_np_started, "TX-INJ 0x5000");
}

static void send_link_ack(uint8_t rx_seq) {
    uint8_t pkt[16];
    int (*write_fn)(const uint8_t *, size_t);

    pthread_mutex_lock(&g_mu);
    if (!g_real_write) {
        pthread_mutex_unlock(&g_mu);
        return;
    }
    write_fn = g_real_write;
    pkt[0] = 0xff;
    pkt[1] = 0x5a;
    pkt[4] = 0x40;
    pkt[5] = (uint8_t)(g_last_tx_seq + g_tx_seq_offset);
    pkt[6] = rx_seq;
    pkt[7] = g_ctrl_sess_id;
    iap2_link_reseal(pkt, 9);
    pthread_mutex_unlock(&g_mu);

    write_fn(pkt, 9);
}

static uint64_t rd_be_uint(const uint8_t *p, size_t vlen) {
    uint64_t v = 0;
    size_t n = vlen > 8 ? 8 : vlen;
    for (size_t i = 0; i < n; i++) v = (v << 8) | p[i];
    return v;
}

static void parse_route_guidance_update(const uint8_t *msg, size_t mlen) {
    size_t off = 6;
    int have_state = 0;
    uint8_t state = 0;
    int have_dist = 0;
    uint32_t dist_m = 0;
    int have_dest_m = 0;
    uint32_t dest_m = 0;
    int have_eta_ts = 0;
    uint64_t eta_ts = 0;
    int have_rem_sec = 0;
    uint64_t rem_sec = 0;
    int have_idx = 0;
    uint16_t idx = 0;

    while (off + 4 <= mlen) {
        uint16_t plen = rd_be16(msg + off);
        uint16_t pid = rd_be16(msg + off + 2);
        if (plen < 4 || off + plen > mlen) break;
        const uint8_t *pval = msg + off + 4;
        size_t vlen = (size_t)plen - 4;

        switch (pid) {
            case 1: /* RouteGuidanceState */
                if (vlen >= 1) { state = pval[0]; have_state = 1; }
                break;
            case 5: /* EstimatedTimeOfArrival (Unix epoch seconds) */
                if (vlen >= 4 && vlen <= 8) { eta_ts = rd_be_uint(pval, vlen); have_eta_ts = 1; }
                break;
            case 6: /* TimeRemaining (seconds) */
                if (vlen >= 1 && vlen <= 8) { rem_sec = rd_be_uint(pval, vlen); have_rem_sec = 1; }
                break;
            case 7: /* DistanceRemaining (meters) */
                if (vlen >= 1 && vlen <= 8) {
                    uint64_t d = rd_be_uint(pval, vlen);
                    dest_m = (d > 20000000ULL) ? 20000000u : (uint32_t)d;
                    have_dest_m = 1;
                }
                break;
            case 10: /* DistanceRemainingToNextManeuver (uint32 m) */
                if (vlen == 4) { dist_m = rd_be32(pval); have_dist = 1; }
                else if (vlen == 2) { dist_m = rd_be16(pval); have_dist = 1; }
                break;
            case 13: /* Active maneuver index list (uint16[]) */
                if (vlen >= 2) { idx = rd_be16(pval); have_idx = 1; }
                break;
            default:
                break;
        }
        off += plen;
    }

    if (have_state) {
        /* 0=NotSet, 2=Arrived; 1/3/4/5/6 = Active/Proceed/Loading/Rerouting */
        if (state == 0 || state == 2) {
            reset_guidance_state();
            write_turns_file(0, 0, 0, 0, "");
            return;
        }
        g_turns_active = 1;
    }
    if (have_dist) {
        g_cur_dist_m = dist_m;
        g_have_cur_dist = 1;
    }
    if (have_dest_m) {
        g_dest_m = dest_m;
        g_have_dest_m = 1;
    }
    if (have_eta_ts && eta_ts > 0) {
        time_t t = (time_t)eta_ts;
        struct tm tm_loc;
        if (localtime_r(&t, &tm_loc) != NULL) {
            g_eta_hour = tm_loc.tm_hour;
            g_eta_min = tm_loc.tm_min;
            g_have_eta = 1;
        }
    } else if (have_rem_sec && rem_sec > 0) {
        time_t t = time(NULL) + (time_t)rem_sec;
        struct tm tm_loc;
        if (localtime_r(&t, &tm_loc) != NULL) {
            g_eta_hour = tm_loc.tm_hour;
            g_eta_min = tm_loc.tm_min;
            g_have_eta = 1;
        }
    }
    if (have_idx) {
        g_active_m_idx = idx;
    }
    publish_current_guidance();
}

static void parse_maneuver_update(const uint8_t *msg, size_t mlen) {
    size_t off = 6;
    uint16_t idx = 0;
    int have_type = 0;
    uint16_t mtype = 0;
    int have_dist = 0;
    uint32_t dist_m = 0;
    char road[64];
    char desc[64];
    road[0] = '\0';
    desc[0] = '\0';

    while (off + 4 <= mlen) {
        uint16_t plen = rd_be16(msg + off);
        uint16_t pid = rd_be16(msg + off + 2);
        if (plen < 4 || off + plen > mlen) break;
        const uint8_t *pval = msg + off + 4;
        size_t vlen = (size_t)plen - 4;

        switch (pid) {
            case 1: /* Maneuver Index */
                if (vlen == 2) idx = rd_be16(pval);
                else if (vlen == 1) idx = pval[0];
                break;
            case 2: /* ManeuverDescription */
                sanitize_street(desc, sizeof(desc), pval, vlen);
                break;
            case 3: /* ManeuverType */
                if (vlen == 1) { mtype = pval[0]; have_type = 1; }
                else if (vlen >= 2) { mtype = rd_be16(pval); have_type = 1; }
                break;
            case 4: /* AfterManeuverRoadName */
                sanitize_street(road, sizeof(road), pval, vlen);
                break;
            case 5: /* DistanceBetweenManeuvers (uint32 m) */
                if (vlen == 4) { dist_m = rd_be32(pval); have_dist = 1; }
                else if (vlen == 2) { dist_m = rd_be16(pval); have_dist = 1; }
                break;
            default:
                break;
        }
        off += plen;
    }

    if (idx < MAX_MANEUVERS) {
        cp_maneuver_t *m = &g_maneuvers[idx];
        m->valid = 1;
        if (have_type) m->mtype = mtype;
        if (have_dist) m->dist_between_m = dist_m;
        if (road[0] != '\0') snprintf(m->road, sizeof(m->road), "%s", road);
        if (desc[0] != '\0') snprintf(m->desc, sizeof(m->desc), "%s", desc);
    }
    publish_current_guidance();
}

static int hook_write(const uint8_t *buf, size_t len) {
    if (!g_real_write) return -EINVAL;
    enum cp_mode mode = read_mode();
    if (mode == MODE_OFF || !buf || !iap2_link_valid(buf, len)) {
        return g_real_write(buf, len);
    }

    uint8_t local[PKT_MAX];
    if (len > sizeof(local)) {
        return g_real_write(buf, len);
    }
    memcpy(local, buf, len);
    uint16_t pkt_len = rd_be16(local + 2);
    uint8_t ctrl = local[4];

    pthread_mutex_lock(&g_mu);
    if (ctrl & 0x80) {
        g_tx_seq_offset = 0;
        g_patched_id = 0;
        g_rg_started = 0;
        g_np_started = 0;
        g_last_tx_seq = local[5];
        g_widget_visible = 0;
        reset_guidance_state();
        if (pkt_len > 14) {
            const uint8_t *sp = local + 9;
            size_t spl = (size_t)pkt_len - 10;
            for (size_t i = 4; i + 2 < spl; i += 3) {
                if (sp[i + 1] == 0x00) {
                    g_ctrl_sess_id = sp[i];
                    break;
                }
            }
        }
        log_fmt("TX SYN", local, pkt_len);
        pthread_mutex_unlock(&g_mu);
        return g_real_write(local, len);
    }

    if (pkt_len > 10) {
        g_last_tx_seq = local[5];
    }

    if (g_tx_seq_offset != 0 && ((ctrl & 0x40) || pkt_len > 10)) {
        local[5] = (uint8_t)(local[5] + g_tx_seq_offset);
        local[8] = iap2_cksum(local, 8);
    }

    const uint8_t *send_ptr = local;
    size_t send_len = len;
    uint8_t patched[PKT_MAX];

    if (pkt_len > 15 && local[7] == g_ctrl_sess_id && local[9] == 0x40 && local[10] == 0x40) {
        uint16_t msg_id = rd_be16(local + 13);
        if (msg_id == 0x1d01) {
            log_fmt("TX 0x1d01", local, pkt_len);
            if (mode == MODE_ACTIVE && !g_disable_rg_id) {
                size_t nlen = patch_identification_pkt(local, pkt_len, patched, sizeof(patched));
                if (nlen > 0) {
                    g_patched_id = 1;
                    send_ptr = patched;
                    send_len = nlen;
                    log_fmt("TX-PATCH 0x1d01", patched, nlen);
                }
            }
        }
    }
    pthread_mutex_unlock(&g_mu);

    int rc = g_real_write(send_ptr, send_len);
    if (send_ptr == patched && rc == (int)send_len) return (int)len;
    return rc;
}

static int hook_read(uint8_t **out_buf, size_t *out_len, int timeout_ms) {
    if (!g_real_read) return -EINVAL;
    int rc = g_real_read(out_buf, out_len, timeout_ms);
    if (rc < 0 || !out_buf || !*out_buf || !out_len || *out_len < 9) return rc;

    enum cp_mode mode = read_mode();
    if (mode == MODE_OFF) return rc;

    uint8_t *b = *out_buf;
    size_t len = *out_len;
    if (!iap2_link_valid(b, len)) return rc;

    uint16_t pkt_len = rd_be16(b + 2);
    uint8_t ctrl = b[4];

    pthread_mutex_lock(&g_mu);
    if (pkt_len > 10) {
        g_last_rx_seq = b[5];
    }
    if (g_tx_seq_offset != 0 && (ctrl & 0x40)) {
        b[6] = (uint8_t)(b[6] - g_tx_seq_offset);
        b[8] = iap2_cksum(b, 8);
    }

    int trigger_rg = 0;
    int ack_52 = 0;
    uint8_t rx_seq = b[5];
    if (pkt_len > 15 && b[7] == g_ctrl_sess_id && b[9] == 0x40 && b[10] == 0x40) {
        const uint8_t *msg = b + 9;
        size_t mlen = (size_t)pkt_len - 10;
        uint16_t msg_id = rd_be16(msg + 4);
        if (msg_id == 0x1d02) {
            log_fmt("RX 0x1d02", b, pkt_len);
            if (mode == MODE_ACTIVE && g_patched_id && !g_disable_rg_id && !g_rg_started) {
                trigger_rg = 1;
            }
        } else if (msg_id == 0x1d03) {
            log_fmt("RX 0x1d03", b, pkt_len);
            if (g_patched_id) {
                g_disable_rg_id = 1;
                g_patched_id = 0;
            }
        } else if ((msg_id >> 8) == 0x52) {
            log_fmt("RX 0x52xx", b, pkt_len);
            ack_52 = 1;
            if (mode == MODE_ACTIVE) {
                if (msg_id == 0x5201) parse_route_guidance_update(msg, mlen);
                else if (msg_id == 0x5202) parse_maneuver_update(msg, mlen);
            }
        } else if ((msg_id >> 8) == 0x50) {
            log_fmt("RX 0x50xx", b, pkt_len);
        }
    }
    pthread_mutex_unlock(&g_mu);
    if (ack_52) send_link_ack(rx_seq);
    if (trigger_rg) {
        send_start_route_guidance();
        send_start_now_playing();
    }
    return rc;
}

typedef int (*mms_conf_get_param_list_fn)(const char *key, char ***out_list, int *out_count);
typedef void *(*g_malloc0_fn)(size_t n_bytes);
typedef char *(*g_strdup_fn)(const char *str);

static int is_ipod_player_proc(void) {
    if (g_is_ipod_player) return 1;
    return program_invocation_short_name &&
           strcmp(program_invocation_short_name, "ipod-player") == 0;
}

int MMS_CONF_get_param_list(const char *key, char ***out_list, int *out_count) {
    if (is_ipod_player_proc() && key && out_list && out_count &&
        strcmp(key, "ipod_carplay_media_functions") == 0 &&
        read_mode() == MODE_ACTIVE) {
        static const char *const k_funcs[] = {"nowplay", "ctrl", "art", "smart", "launch"};
        const int n = (int)(sizeof(k_funcs) / sizeof(k_funcs[0]));
        g_malloc0_fn gm = (g_malloc0_fn)dlsym(RTLD_NEXT, "g_malloc0");
        g_strdup_fn gs = (g_strdup_fn)dlsym(RTLD_NEXT, "g_strdup");
        char **arr = gm ? (char **)gm((size_t)(n + 1) * sizeof(char *))
                        : (char **)calloc((size_t)(n + 1), sizeof(char *));
        if (arr) {
            int ok = 1;
            for (int i = 0; i < n; i++) {
                arr[i] = gs ? gs(k_funcs[i]) : strdup(k_funcs[i]);
                if (!arr[i]) { ok = 0; break; }
            }
            if (ok) {
                *out_list = arr;
                *out_count = n;
                const char *msg = "CONF-OVERRIDE ipod_carplay_media_functions=nowplay;ctrl;art;smart;launch\n";
                log_write(msg, (int)strlen(msg));
                return 0;
            }
        }
    }
    mms_conf_get_param_list_fn real_fn =
        (mms_conf_get_param_list_fn)dlsym(RTLD_NEXT, "MMS_CONF_get_param_list");
    if (!real_fn) return -1;
    return real_fn(key, out_list, out_count);
}

void iAP_register_comm_ops(iap_comm_ops_t *ops) {
    if (!g_real_register_comm_ops) {
        g_real_register_comm_ops = (void (*)(iap_comm_ops_t *))dlsym(RTLD_NEXT, "iAP_register_comm_ops");
    }
    if (!g_real_register_comm_ops) return;
    if (!g_is_ipod_player || !ops) {
        g_real_register_comm_ops(ops);
        return;
    }

    pthread_mutex_lock(&g_mu);
    g_wrapped_ops = *ops;
    if (ops->write_fn && ops->write_fn != hook_write) {
        g_real_write = ops->write_fn;
        g_wrapped_ops.write_fn = hook_write;
    }
    if (ops->read_fn && ops->read_fn != hook_read) {
        g_real_read = ops->read_fn;
        g_wrapped_ops.read_fn = hook_read;
    }
    char msg[96];
    int n = snprintf(msg, sizeof(msg), "hooked comm_ops transport=%d write=%p read=%p\n",
                     ops->transport_type, (void *)g_real_write, (void *)g_real_read);
    log_write(msg, n);
    pthread_mutex_unlock(&g_mu);

    g_real_register_comm_ops(&g_wrapped_ops);
}

__attribute__((constructor))
static void nacu06_cp_turns_init(void) {
    if (program_invocation_short_name &&
        strcmp(program_invocation_short_name, "ipod-player") == 0) {
        g_is_ipod_player = 1;
        char msg[80];
        int n = snprintf(msg, sizeof(msg), "nacu06cpturns loaded pid=%d mode=%d\n",
                         (int)getpid(), (int)read_mode());
        log_write(msg, n);
    }
}
