// Complément SystemConfiguration pour Darling : symboles réseau absents du
// framework d'origine (utilisés par VirtualBox et d'autres applications).
// Ce fichier est compilé en wrapper qui réexporte le framework d'origine ;
// il est installé dans le rootfs Darling par apply-sc-compat.py.
#include <stddef.h>

typedef const void *CFTypeRef;
typedef const void *CFStringRef;
typedef const void *CFAllocatorRef;
typedef const void *CFArrayRef;

extern CFStringRef CFStringCreateWithCString(CFAllocatorRef alloc, const char *cStr, unsigned int encoding);
extern CFTypeRef CFRetain(CFTypeRef cf);
extern CFStringRef SCNetworkInterfaceGetBSDName(CFTypeRef interface);
extern CFStringRef SCNetworkInterfaceGetInterfaceType(CFTypeRef interface);
extern CFArrayRef CFArrayCreate(CFAllocatorRef alloc, const void **values, long numValues, const void *callBacks);
extern const void * const kCFTypeArrayCallBacks;
extern const void * const kSCNetworkInterfaceTypeIEEE80211;
extern unsigned char CFEqual(CFTypeRef a, CFTypeRef b);

enum { kCFStringEncodingUTF8Compat = 0x08000100 };

// Marqueur utilisé par apply-sc-compat.py pour reconnaître le wrapper.
__attribute__((used)) const char darling_sc_compat_marker[] = "DARLING_SC_COMPAT_WRAPPER_V1";

CFStringRef SCNetworkInterfaceGetLocalizedDisplayName(CFTypeRef interface) {
    if (interface != NULL) {
        CFStringRef bsd = SCNetworkInterfaceGetBSDName(interface);
        if (bsd != NULL) {
            return (CFStringRef)CFRetain(bsd);
        }
        CFStringRef type = SCNetworkInterfaceGetInterfaceType(interface);
        if (type != NULL && CFEqual(type, kSCNetworkInterfaceTypeIEEE80211)) {
            return CFStringCreateWithCString(NULL, "Wi-Fi", kCFStringEncodingUTF8Compat);
        }
    }
    return CFStringCreateWithCString(NULL, "Ethernet", kCFStringEncodingUTF8Compat);
}

CFStringRef SCNetworkServiceGetName(CFTypeRef service) {
    (void)service;
    return CFStringCreateWithCString(NULL, "Network Service", kCFStringEncodingUTF8Compat);
}

CFTypeRef SCNetworkSetCopyCurrent(CFTypeRef prefs) {
    if (prefs != NULL) {
        return CFRetain(prefs);
    }
    return CFStringCreateWithCString(NULL, "default", kCFStringEncodingUTF8Compat);
}

CFArrayRef SCNetworkSetCopyServices(CFTypeRef set) {
    (void)set;
    return CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
}
