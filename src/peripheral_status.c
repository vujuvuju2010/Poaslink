#include "peripheral_status.h"
#include <string.h>

peripheral_status_t g_peripheral_status = {0};

bool is_peripheral_available(peripheral_status_enum_t status) {
    return (status == PERIPH_STATUS_OK || status == PERIPH_STATUS_DEGRADED);
}

const char* peripheral_status_string(peripheral_status_enum_t status) {
    switch (status) {
        case PERIPH_STATUS_UNINITIALIZED: return "UNINITIALIZED";
        case PERIPH_STATUS_INITIALIZING:  return "INITIALIZING";
        case PERIPH_STATUS_OK:            return "OK";
        case PERIPH_STATUS_FAILED:        return "FAILED";
        case PERIPH_STATUS_DEGRADED:      return "DEGRADED";
        default:                          return "UNKNOWN";
    }
}
