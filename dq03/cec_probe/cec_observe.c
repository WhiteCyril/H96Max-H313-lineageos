/*
 * Ten-second read-only test of the DQ03 Allwinner CEC receive ioctl.
 * The 32-bit vendor HAL uses ioctl 0xc0346306 with a pointer wrapper.
 * This utility does not send messages or set a logical address.
 */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#define AW_CEC_RECEIVE 0xc0346306UL

struct aw_cec_msg {
    uint32_t len;
    uint32_t timeout_ms;
    uint32_t sequence;
    uint32_t status;
    uint32_t reserved;
    uint8_t frame[32];
};

struct aw_ioctl_arg {
    struct aw_cec_msg *message;
    uint32_t reserved1;
    uint32_t reserved2;
};

_Static_assert(sizeof(void *) == 4, "Build this tool as 32-bit ARM");
_Static_assert(sizeof(struct aw_cec_msg) == 52, "Unexpected CEC message layout");
_Static_assert(sizeof(struct aw_ioctl_arg) == 12, "Unexpected ioctl wrapper layout");

static double now_seconds(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec / 1000000000.0;
}

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1], "--observe") != 0) {
        fprintf(stderr, "Usage: %s --observe (read only, 10 seconds)\n", argv[0]);
        return 2;
    }

    int fd = open("/dev/cec", O_RDWR | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) {
        fprintf(stderr, "open /dev/cec: %s\n", strerror(errno));
        return 1;
    }

    double deadline = now_seconds() + 10.0;
    unsigned count = 0;
    while (now_seconds() < deadline) {
        struct aw_cec_msg msg = {0};
        struct aw_ioctl_arg arg = {&msg, 0, 0};
        int ret = ioctl(fd, AW_CEC_RECEIVE, &arg);
        if (ret < 0) {
            if (errno == EAGAIN || errno == EWOULDBLOCK || errno == ETIMEDOUT) {
                struct timespec pause_time = {0, 100000000};
                nanosleep(&pause_time, NULL);
                continue;
            }
            fprintf(stderr, "CEC receive ioctl: %s (errno=%d)\n",
                    strerror(errno), errno);
            close(fd);
            return 1;
        }
        if (msg.len > 0 && msg.len <= sizeof(msg.frame)) {
            printf("RX");
            for (uint32_t i = 0; i < msg.len; ++i) {
                printf(" %02X", msg.frame[i]);
            }
            printf("\n");
            fflush(stdout);
            count++;
        }
    }

    printf("observed=%u\n", count);
    close(fd);
    return 0;
}
