#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

const char *program_invocation_short_name = "ipod-player";
#define NACU_TMP_DIR "/tmp/nacu_test_tmp"

/* Include implementation directly for thorough white-box unit testing */
#include "nacu06cpturns.c"

static uint8_t g_wire_tx[32][PKT_MAX];
static size_t g_wire_tx_len[32];
static int g_wire_tx_cnt = 0;

static uint8_t g_wire_rx_queue[32][PKT_MAX];
static size_t g_wire_rx_len[32];
static int g_wire_rx_head = 0;
static int g_wire_rx_tail = 0;

static iap_comm_ops_t *g_registered_ops = NULL;

static int mock_write(const uint8_t *buf, size_t len) {
    assert(g_wire_tx_cnt < 32);
    memcpy(g_wire_tx[g_wire_tx_cnt], buf, len);
    g_wire_tx_len[g_wire_tx_cnt] = len;
    g_wire_tx_cnt++;
    return (int)len;
}

static int mock_read(uint8_t **out_buf, size_t *out_len, int timeout_ms) {
    (void)timeout_ms;
    if (g_wire_rx_head >= g_wire_rx_tail) return -1;
    size_t l = g_wire_rx_len[g_wire_rx_head];
    uint8_t *p = malloc(l);
    memcpy(p, g_wire_rx_queue[g_wire_rx_head], l);
    *out_buf = p;
    *out_len = l;
    g_wire_rx_head++;
    return 0;
}

static void push_rx(const uint8_t *buf, size_t len) {
    assert(g_wire_rx_tail < 32);
    memcpy(g_wire_rx_queue[g_wire_rx_tail], buf, len);
    g_wire_rx_len[g_wire_rx_tail] = len;
    g_wire_rx_tail++;
}

static size_t build_ctrl_pkt(uint8_t *out, uint8_t ctrl, uint8_t seq, uint8_t ack, uint8_t sess,
                             uint16_t msg_id, const uint8_t *params, size_t params_len) {
    out[0] = 0xff; out[1] = 0x5a;
    out[4] = ctrl; out[5] = seq; out[6] = ack; out[7] = sess;
    uint16_t mlen = (uint16_t)(6 + params_len);
    out[9] = 0x40; out[10] = 0x40;
    wr_be16(out + 11, mlen);
    wr_be16(out + 13, msg_id);
    if (params_len > 0 && params) memcpy(out + 15, params, params_len);
    size_t pkt_len = 9 + mlen + 1;
    iap2_link_reseal(out, pkt_len);
    return pkt_len;
}

static void verify_link_checksums(const uint8_t *pkt, size_t len) {
    assert(iap2_link_valid(pkt, len));
    uint16_t plen = rd_be16(pkt + 2);
    assert(plen == len);
    if (plen > 10) {
        uint8_t s = 0;
        for (size_t i = 9; i < plen; i++) s = (uint8_t)(s + pkt[i]);
        assert(s == 0);
    }
}

int main(void) {
    mkdir(NACU_TMP_DIR, 0755);
    unlink(LOG_PATH);
    unlink(MODE_PATH);
    unlink(TURNS_PATH);

    g_is_ipod_player = 1;
    g_real_write = mock_write;
    g_real_read = mock_read;
    iap_comm_ops_t orig = { NULL, mock_write, mock_read, NULL, NULL, 2 };
    g_wrapped_ops = orig;
    g_wrapped_ops.write_fn = hook_write;
    g_wrapped_ops.read_fn = hook_read;
    g_registered_ops = &g_wrapped_ops;

    /* 1. SYN packet with Control Session ID = 0x0b */
    uint8_t syn[64];
    uint8_t syn_pl[] = { 1, 4, 0x04, 0x00, 0x0b, 0x00, 0x01 }; /* ctrl sess = 0x0b */
    syn[0] = 0xff; syn[1] = 0x5a; syn[4] = 0x80; syn[5] = 0x10; syn[6] = 0x00; syn[7] = 0x00;
    memcpy(syn + 9, syn_pl, sizeof(syn_pl));
    size_t syn_len = 9 + sizeof(syn_pl) + 1;
    iap2_link_reseal(syn, syn_len);
    assert(g_registered_ops->write_fn(syn, syn_len) == (int)syn_len);
    assert(g_ctrl_sess_id == 0x0b);

    /* 2. 0x1d01 IdentificationInformation (pid 6 + pid 7) */
    uint8_t p_id[128];
    size_t pl = 0;
    uint8_t sent_msgs[] = { 0x50, 0x02, 0x68, 0x02 };
    uint8_t recv_msgs[] = { 0x50, 0x01, 0x68, 0x01 };
    pl += append_tlv(p_id + pl, sizeof(p_id) - pl, 6, sent_msgs, sizeof(sent_msgs));
    pl += append_tlv(p_id + pl, sizeof(p_id) - pl, 7, recv_msgs, sizeof(recv_msgs));
    uint8_t pkt_1d01[256];
    size_t len_1d01 = build_ctrl_pkt(pkt_1d01, 0x40, 0x11, 0x20, 0x0b, 0x1d01, p_id, pl);
    assert(g_registered_ops->write_fn(pkt_1d01, len_1d01) == (int)len_1d01);
    assert(g_wire_tx_cnt == 2);
    const uint8_t *patched = g_wire_tx[1];
    size_t patched_len = g_wire_tx_len[1];
    verify_link_checksums(patched, patched_len);
    assert(patched_len > len_1d01);

    /* Check that 0x5200/0x5203/0x5201/0x5202 and pid 30 exist in patched 0x1d01 */
    const uint8_t *m = patched + 9;
    uint16_t mlen = rd_be16(m + 2);
    assert(mlen == patched_len - 10);
    int found6 = 0, found7 = 0, found30 = 0;
    for (size_t o = 6; o + 4 <= mlen;) {
        uint16_t tl = rd_be16(m + o);
        uint16_t ti = rd_be16(m + o + 2);
        if (ti == 6) {
            assert(u16_list_has(m + o + 4, tl - 4, 0x5200));
            assert(u16_list_has(m + o + 4, tl - 4, 0x5203));
            found6 = 1;
        } else if (ti == 7) {
            assert(u16_list_has(m + o + 4, tl - 4, 0x5201));
            assert(u16_list_has(m + o + 4, tl - 4, 0x5202));
            found7 = 1;
        } else if (ti == 30) {
            found30 = 1;
        }
        o += tl;
    }
    assert(found6 && found7 && found30);

    /* 3. RX 0x1d02 IdentificationAccepted -> should auto-inject 0x5200 and 0x5000! */
    uint8_t pkt_1d02[64];
    size_t len_1d02 = build_ctrl_pkt(pkt_1d02, 0x40, 0x21, 0x11, 0x0b, 0x1d02, NULL, 0);
    push_rx(pkt_1d02, len_1d02);
    uint8_t *rx_b = NULL; size_t rx_l = 0;
    assert(g_registered_ops->read_fn(&rx_b, &rx_l, 100) == 0);
    free(rx_b);
    assert(g_wire_tx_cnt == 4);
    verify_link_checksums(g_wire_tx[2], g_wire_tx_len[2]);
    assert(g_wire_tx[2][5] == 0x12); /* seq 0x11 + 1 */
    assert(g_wire_tx[2][6] == 0x21); /* ack 0x21 */
    assert(rd_be16(g_wire_tx[2] + 13) == 0x5200);
    verify_link_checksums(g_wire_tx[3], g_wire_tx_len[3]);
    assert(g_wire_tx[3][5] == 0x13); /* seq 0x11 + 2 */
    assert(rd_be16(g_wire_tx[3] + 13) == 0x5000);
    assert(g_tx_seq_offset == 2);

    /* 4. Next TX from libiap (seq 0x12) must become 0x14, and RX ack 0x14 must become 0x12 */
    uint8_t pkt_next[64];
    size_t len_next = build_ctrl_pkt(pkt_next, 0x40, 0x12, 0x21, 0x0b, 0x4e01, NULL, 0);
    assert(g_registered_ops->write_fn(pkt_next, len_next) == (int)len_next);
    assert(g_wire_tx[4][5] == 0x14);
    verify_link_checksums(g_wire_tx[4], g_wire_tx_len[4]);

    /* 5. RX real live 5202-0, 5202-1, 5201-d packets captured from DS7 */
    uint8_t p5202_0[64]; size_t l5202_0 = 0;
    uint8_t idx0[2] = {0, 0};
    uint8_t mtype0 = 11; /* FollowRoad -> dway 8 */
    const char *rd0 = "590. Sk.";
    l5202_0 += append_tlv(p5202_0 + l5202_0, sizeof(p5202_0) - l5202_0, 1, idx0, 2);
    l5202_0 += append_tlv(p5202_0 + l5202_0, sizeof(p5202_0) - l5202_0, 3, &mtype0, 1);
    l5202_0 += append_tlv(p5202_0 + l5202_0, sizeof(p5202_0) - l5202_0, 4, (const uint8_t *)rd0, strlen(rd0) + 1);
    uint8_t pkt_5202_0[128];
    size_t len_5202_0 = build_ctrl_pkt(pkt_5202_0, 0x40, 0x22, 0x14, 0x0b, 0x5202, p5202_0, l5202_0);
    push_rx(pkt_5202_0, len_5202_0);
    assert(g_registered_ops->read_fn(&rx_b, &rx_l, 100) == 0);
    assert(rx_b[6] == 0x12); /* adjusted back for libiap.so */
    verify_link_checksums(rx_b, rx_l);
    free(rx_b);

    uint8_t p5202_1[128]; size_t l5202_1 = 0;
    uint8_t idx1[2] = {0, 1};
    uint8_t mtype1 = 2; /* RightTurn -> dway 4 */
    const char *desc1 = "Döner kavşakta 2. çıkıştan çıkın";
    const char *rd1 = "Karşıyaka Cd.";
    uint8_t dist1_be[4] = {0, 0, 0x01, 0x5e}; /* 350 m */
    l5202_1 += append_tlv(p5202_1 + l5202_1, sizeof(p5202_1) - l5202_1, 1, idx1, 2);
    l5202_1 += append_tlv(p5202_1 + l5202_1, sizeof(p5202_1) - l5202_1, 2, (const uint8_t *)desc1, strlen(desc1) + 1);
    l5202_1 += append_tlv(p5202_1 + l5202_1, sizeof(p5202_1) - l5202_1, 3, &mtype1, 1);
    l5202_1 += append_tlv(p5202_1 + l5202_1, sizeof(p5202_1) - l5202_1, 4, (const uint8_t *)rd1, strlen(rd1) + 1);
    l5202_1 += append_tlv(p5202_1 + l5202_1, sizeof(p5202_1) - l5202_1, 5, dist1_be, 4);
    uint8_t pkt_5202_1[128];
    size_t len_5202_1 = build_ctrl_pkt(pkt_5202_1, 0x40, 0x23, 0x13, 0x0b, 0x5202, p5202_1, l5202_1);
    push_rx(pkt_5202_1, len_5202_1);
    assert(g_registered_ops->read_fn(&rx_b, &rx_l, 100) == 0);
    free(rx_b);

    /* 5201 active (state=6), dist=150m, dest=9700m, rem=840s, active maneuver idx=1 */
    uint8_t p5201[96]; size_t l5201 = 0;
    uint8_t st = 6;
    uint8_t rem_be[8] = {0, 0, 0, 0, 0, 0, 0x03, 0x48}; /* 840 s */
    uint8_t dest_be[4] = {0, 0, 0x25, 0xe4}; /* 9700 m */
    uint8_t dist_be[4] = {0, 0, 0, 150};
    l5201 += append_tlv(p5201 + l5201, sizeof(p5201) - l5201, 1, &st, 1);
    l5201 += append_tlv(p5201 + l5201, sizeof(p5201) - l5201, 6, rem_be, 8);
    l5201 += append_tlv(p5201 + l5201, sizeof(p5201) - l5201, 7, dest_be, 4);
    l5201 += append_tlv(p5201 + l5201, sizeof(p5201) - l5201, 10, dist_be, 4);
    l5201 += append_tlv(p5201 + l5201, sizeof(p5201) - l5201, 13, idx1, 2);
    uint8_t pkt_5201[160];
    size_t len_5201 = build_ctrl_pkt(pkt_5201, 0x40, 0x24, 0x13, 0x0b, 0x5201, p5201, l5201);
    push_rx(pkt_5201, len_5201);
    assert(g_registered_ops->read_fn(&rx_b, &rx_l, 100) == 0);
    free(rx_b);

    FILE *tf = fopen(TURNS_PATH, "r");
    assert(tf != NULL);
    char tbuf[384] = {0};
    fread(tbuf, 1, sizeof(tbuf) - 1, tf);
    fclose(tf);
    printf("Generated /tmp/nacu06-turns:\n%s", tbuf);
    assert(strstr(tbuf, "status 0\n") != NULL);
    assert(strstr(tbuf, "dway 4\n") != NULL);
    assert(strstr(tbuf, "ddist 150\n") != NULL);
    assert(strstr(tbuf, "dexit 2\n") != NULL);
    assert(strstr(tbuf, "dstreet Karşıyaka Cd.\n") != NULL);
    assert(strstr(tbuf, "dest 9700\n") != NULL);
    assert(strstr(tbuf, "flagicon 0\n") != NULL);
    assert(strstr(tbuf, "eta ") != NULL);
    assert(strstr(tbuf, "etaicon 0\n") != NULL);

    /* 6. Route ends (0x5201 state=0) -> status 1 */
    uint8_t st0 = 0;
    uint8_t p5201_end[16];
    size_t l5201_end = append_tlv(p5201_end, sizeof(p5201_end), 1, &st0, 1);
    uint8_t pkt_end[64];
    size_t len_end = build_ctrl_pkt(pkt_end, 0x40, 0x24, 0x13, 0x0b, 0x5201, p5201_end, l5201_end);
    push_rx(pkt_end, len_end);
    assert(g_registered_ops->read_fn(&rx_b, &rx_l, 100) == 0);
    free(rx_b);

    tf = fopen(TURNS_PATH, "r");
    memset(tbuf, 0, sizeof(tbuf));
    fread(tbuf, 1, sizeof(tbuf) - 1, tf);
    fclose(tf);
    assert(strstr(tbuf, "status 1\n") != NULL);

    /* 7. MMS_CONF_get_param_list override enables nowplay;ctrl;art;smart;launch for CarPlay */
    char **funcs = NULL;
    int fcnt = 0;
    g_is_ipod_player = 1;
    assert(MMS_CONF_get_param_list("ipod_carplay_media_functions", &funcs, &fcnt) == 0);
    assert(fcnt == 5 && funcs != NULL);
    assert(strcmp(funcs[0], "nowplay") == 0);
    assert(strcmp(funcs[1], "ctrl") == 0);
    assert(strcmp(funcs[2], "art") == 0);
    assert(strcmp(funcs[3], "smart") == 0);
    assert(strcmp(funcs[4], "launch") == 0);
    assert(funcs[5] == NULL);
    for (int i = 0; i < fcnt; i++) free(funcs[i]);
    free(funcs);

    puts("ALL TESTS PASSED");
    return 0;
}
