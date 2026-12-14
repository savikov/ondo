#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/// One contact as reported by the (private) MultitouchSupport framework.
/// Coordinates are normalized 0...1 with the origin at the bottom-left of the trackpad.
typedef struct {
    float x;
    float y;
    float size;       // total contact "weight" (zTotal) — used for palm rejection
    float major;      // major axis of the contact ellipse
    float minor;      // minor axis of the contact ellipse
    float angle;
    int32_t identifier; // stable id of the contact while the finger is down
    int32_t state;      // 3 = making contact, 4 = touching, others = hovering / leaving
} TZRawTouch;

typedef void (*TZFrameCallback)(void *ctx, uint64_t device, bool builtIn,
                                const TZRawTouch *touches, int32_t count, double timestamp);

/// True if the private framework could be loaded and exposes the symbols we need.
bool tz_mt_available(void);
bool tz_mt_devices_changed(void);

/// Registers the frame callback on every multitouch device not yet registered
/// (safe to call repeatedly to pick up newly connected trackpads).
/// Returns the number of devices currently being observed.
int32_t tz_mt_start(TZFrameCallback cb, void *ctx);

/// Stops all devices and unregisters callbacks.
void tz_mt_stop(void);

#ifdef __cplusplus
}
#endif

#endif
