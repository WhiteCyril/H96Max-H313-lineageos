/*
 * One-shot DQ03 HDMI-CEC Deck Status experiment.
 *
 * The Allwinner 32-bit hdmi_cec.cupid.so transmits with ioctl 0xc0346305
 * and a pointer to a 52-byte structure in a 12-byte 32-bit wrapper.
 * Disassembly shows length at offset 0, timeout at offset 4, result at
 * offset 12, and frame bytes at offset 20 of the pointed-to structure.
 * This program only sends after the explicit --send argument.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define AW_CEC_TRANSMIT 0xc0346305UL

struct aw_cec_msg {
    uint32_t len;
    uint32_t timeout_ms;
    uint32_t sequence;
    uint32_t status;
    uint32_t reserved;
    uint8_t frame[32];
};

_Static_assert(sizeof(struct aw_cec_msg) == 52, "Unexpected Allwinner CEC layout");

struct aw_ioctl_arg {
    struct aw_cec_msg *message;
    uint32_t reserved1;
    uint32_t reserved2;
};

_Static_assert(sizeof(void *) == 4, "Build this tool as 32-bit ARM");
_Static_assert(sizeof(struct aw_ioctl_arg) == 12, "Unexpected ioctl wrapper layout");

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1], "--send") != 0) {
        fprintf(stderr, "Usage: %s --send\n", argv[0]);
        fprintf(stderr, "Sends one CEC Deck Status frame: 40 1B 20\n");
        return 2;
    }

    struct aw_cec_msg msg = {0};
    msg.len = 3;
    msg.timeout_ms = 1000;
    msg.frame[0] = 0x40; /* playback logical address 4 -> TV address 0 */
    msg.frame[1] = 0x1b; /* Deck Status */
    msg.frame[2] = 0x20; /* LG status used by working libCEC */

    int fd = open("/dev/cec", O_RDWR | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "open /dev/cec: %s\n", strerror(errno));
        return 1;
    }

    struct aw_ioctl_arg arg = {&msg, 0, 0};
    int ret = ioctl(fd, AW_CEC_TRANSMIT, &arg);
    if (ret < 0) {
        int saved_errno = errno;
        fprintf(stderr, "CEC transmit ioctl: %s (errno=%d)\n",
                strerror(saved_errno), saved_errno);
        close(fd);
        return 1;
    }

    printf("ioctl_ret=%d driver_status=%u frame=%02X %02X %02X\n",
           ret, msg.status, msg.frame[0], msg.frame[1], msg.frame[2]);
    close(fd);
    return msg.status == 1 ? 0 : 1;
}
