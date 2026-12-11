/*
 * Read-only probe for the Linux HDMI-CEC userspace API on DQ03.
 * It opens /dev/cec and requests adapter capabilities. No CEC frame is sent.
 */
#include <errno.h>
#include <fcntl.h>
#include <linux/cec.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(void) {
    int fd = open("/dev/cec", O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        fprintf(stderr, "open /dev/cec: %s\n", strerror(errno));
        return 1;
    }

    struct cec_caps caps = {0};
    if (ioctl(fd, CEC_ADAP_G_CAPS, &caps) < 0) {
        fprintf(stderr, "CEC_ADAP_G_CAPS: %s (errno=%d)\n",
                strerror(errno), errno);
        close(fd);
        return 2;
    }

    printf("driver=%s\nname=%s\navailable_log_addrs=%u\n"
           "capabilities=0x%08x\nversion=0x%08x\n",
           caps.driver, caps.name, caps.available_log_addrs,
           caps.capabilities, caps.version);
    close(fd);
    return 0;
}
