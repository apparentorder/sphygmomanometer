#define _POSIX_C_SOURCE 200809L
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int32_t sphygmo_set_profile(const uint8_t *name, size_t len) {
    char buf[256];
    if (name == NULL || len == 0 || len >= sizeof buf) return -1;
    memcpy(buf, name, len);
    buf[len] = '\0';
    return setenv("AWS_PROFILE", buf, 1);
}
