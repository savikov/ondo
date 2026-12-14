#include "CMultitouch.h"
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <string.h>
#include <pthread.h>

// ---- Private MultitouchSupport ABI (reverse-engineered, stable for >10 years) ----
typedef void *MTDeviceRef;

typedef struct { float x, y; } MTPoint;
typedef struct { MTPoint position; MTPoint velocity; } MTVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;
    int32_t fingerID;
    int32_t handID;
    MTVector normalized;
    float size;
    int32_t field9;
    float angle;
    float majorAxis;
    float minorAxis;
    MTVector absolute;
    int32_t field14;
    int32_t field15;
    float density;
} MTTouch;

typedef void (*MTContactCallback)(MTDeviceRef, MTTouch *, int32_t, double, int32_t);

typedef CFArrayRef (*fn_CreateList)(void);
typedef int (*fn_Register)(MTDeviceRef, MTContactCallback);
typedef void (*fn_Unregister)(MTDeviceRef, MTContactCallback);
typedef int (*fn_Start)(MTDeviceRef, int);
typedef void (*fn_Stop)(MTDeviceRef);
typedef bool (*fn_IsBuiltIn)(MTDeviceRef);
typedef int (*fn_GetDeviceID)(MTDeviceRef, uint64_t *);

static void *g_lib = NULL;
static fn_CreateList g_createList = NULL;
static fn_Register g_register = NULL;
static fn_Unregister g_unregister = NULL;
static fn_Start g_start = NULL;
static fn_Stop g_stop = NULL;
static fn_IsBuiltIn g_isBuiltIn = NULL;
static fn_GetDeviceID g_getDeviceID = NULL;

static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static TZFrameCallback g_cb = NULL;
static void *g_ctx = NULL;

#define MAX_DEVICES 8
static MTDeviceRef g_devices[MAX_DEVICES];
static uint64_t g_deviceIDs[MAX_DEVICES];
static bool g_builtIn[MAX_DEVICES];
static int32_t g_deviceCount = 0;

static bool load(void) {
    if (g_lib) return g_createList && g_register && g_start;
    g_lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    if (!g_lib) return false;
    g_createList = (fn_CreateList)dlsym(g_lib, "MTDeviceCreateList");
    g_register = (fn_Register)dlsym(g_lib, "MTRegisterContactFrameCallback");
    g_unregister = (fn_Unregister)dlsym(g_lib, "MTUnregisterContactFrameCallback");
    g_start = (fn_Start)dlsym(g_lib, "MTDeviceStart");
    g_stop = (fn_Stop)dlsym(g_lib, "MTDeviceStop");
    g_isBuiltIn = (fn_IsBuiltIn)dlsym(g_lib, "MTDeviceIsBuiltIn");
    g_getDeviceID = (fn_GetDeviceID)dlsym(g_lib, "MTDeviceGetDeviceID");
    return g_createList && g_register && g_start;
}

bool tz_mt_available(void) { return load(); }

static int indexOfDevice(MTDeviceRef dev) {
    for (int i = 0; i < g_deviceCount; i++) if (g_devices[i] == dev) return i;
    return -1;
}

static void contactCallback(MTDeviceRef dev, MTTouch *touches, int32_t count, double ts, int32_t frame) {
    (void)frame;
    pthread_mutex_lock(&g_lock);
    int idx = g_cb ? indexOfDevice(dev) : -1;
    if (idx < 0) { pthread_mutex_unlock(&g_lock); return; }

    TZRawTouch out[32];
    int32_t n = count > 32 ? 32 : count;
    for (int32_t i = 0; i < n; i++) {
        out[i].x = touches[i].normalized.position.x;
        out[i].y = touches[i].normalized.position.y;
        out[i].size = touches[i].size;
        out[i].major = touches[i].majorAxis;
        out[i].minor = touches[i].minorAxis;
        out[i].angle = touches[i].angle;
        out[i].identifier = touches[i].identifier;
        out[i].state = touches[i].state;
    }
    g_cb(g_ctx, g_deviceIDs[idx], g_builtIn[idx], out, n, ts);
    pthread_mutex_unlock(&g_lock);
}

static uint64_t deviceID(MTDeviceRef dev) {
    uint64_t did = 0;
    if (g_getDeviceID) g_getDeviceID(dev, &did);
    return did ? did : (uint64_t)(uintptr_t)dev;
}

// Called on the main thread, like start and stop. A fresh list may contain new
// device objects for the same hardware, so compare stable IDs rather than pointers.
bool tz_mt_devices_changed(void) {
    if (!load()) return false;
    CFArrayRef list = g_createList();
    if (!list) return false;
    bool seen[MAX_DEVICES] = {false};
    bool changed = false;
    for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
        uint64_t did = deviceID((MTDeviceRef)CFArrayGetValueAtIndex(list, i));
        int j = 0;
        while (j < g_deviceCount && g_deviceIDs[j] != did) j++;
        if (j < g_deviceCount) seen[j] = true;
        else if (g_deviceCount < MAX_DEVICES) changed = true;
    }
    for (int i = 0; i < g_deviceCount; i++) if (!seen[i]) changed = true;
    CFRelease(list);
    return changed;
}

int32_t tz_mt_start(TZFrameCallback cb, void *ctx) {
    if (!load()) return 0;
    pthread_mutex_lock(&g_lock);
    g_cb = cb;
    g_ctx = ctx;
    pthread_mutex_unlock(&g_lock);
    CFArrayRef list = g_createList();
    if (!list) return g_deviceCount;
    CFIndex total = CFArrayGetCount(list);
    for (CFIndex i = 0; i < total && g_deviceCount < MAX_DEVICES; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        uint64_t did = deviceID(dev);
        bool known = false;
        for (int j = 0; j < g_deviceCount; j++) if (g_deviceIDs[j] == did) { known = true; break; }
        if (known) continue;
        CFRetain(dev); // keep alive after we release the list
        pthread_mutex_lock(&g_lock);
        g_devices[g_deviceCount] = dev;
        g_deviceIDs[g_deviceCount] = did;
        g_builtIn[g_deviceCount] = g_isBuiltIn ? g_isBuiltIn(dev) : false;
        g_deviceCount++;
        pthread_mutex_unlock(&g_lock);
        g_register(dev, contactCallback);
        g_start(dev, 0);
    }
    CFRelease(list);
    return g_deviceCount;
}

void tz_mt_stop(void) {
    pthread_mutex_lock(&g_lock);
    g_cb = NULL;
    g_ctx = NULL;
    pthread_mutex_unlock(&g_lock);
    for (int i = 0; i < g_deviceCount; i++) {
        if (g_unregister) g_unregister(g_devices[i], contactCallback);
        if (g_stop) g_stop(g_devices[i]);
        CFRelease(g_devices[i]);
    }
    g_deviceCount = 0;
}
