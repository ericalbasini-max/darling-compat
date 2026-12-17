// Shim de compatibilité globale pour applications macOS sous Darling.
// Injecté via DYLD_INSERT_LIBRARIES par le lanceur générique `darling-compat`
// et par le lanceur `libreoffice-darling`.
//
// 1. CoreText de Darling renvoie NULL pour kCTFontEnabledAttribute et
//    kCTFontFormatAttribute. LibreOffice (et d'autres applications) passe
//    ensuite ce NULL à CFNumberGetValue sans vérifier, d'où un SIGSEGV.
// 2. Cocotron (AppKit de Darling) n'implémente pas -[NSWindow setDepthLimit:] ;
//    certaines applications l'appellent au démarrage de l'interface graphique.
// 3. Onyx2D n'implémente pas -captureBitmapInRect: pour O2Context_builtin_FT ;
//    -[NSBitmapImageRep initWithFocusedViewRect:] lève alors une exception et
//    fait planter les applications Qt (VirtualBox, etc.).

typedef const void *CFAllocatorRef;
typedef void *CFMutableDataRef;
typedef const void *CFStringRef;
typedef _Bool bool;

typedef struct { double x, y; } CGPoint;
typedef struct { double width, height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef CGRect NSRect;

extern bool CFEqual(const void *a, const void *b);
extern const void * const kCFAllocatorDefault;
extern const void * const kCFBooleanTrue;
extern const void * const kCTFontEnabledAttribute;
extern const void * const kCTFontFormatAttribute;
extern const void *CTFontDescriptorCopyAttribute(const void *descriptor, const void *attribute);
extern const void *CFNumberCreate(const void *allocator, int type, const void *valuePtr);
extern CFStringRef CFStringCreateWithCString(CFAllocatorRef allocator, const char *cStr, unsigned int encoding);
extern CFMutableDataRef CFDataCreateMutable(CFAllocatorRef allocator, long capacity);
extern void CFRelease(const void *cf);

// CoreGraphics / ImageIO / Onyx2D.
extern void *O2SurfaceCreateImage(id surface);
extern void *CGImageCreateWithImageInRect(void *image, CGRect rect);
extern void CGImageRelease(void *image);
extern id CGImageDestinationCreateWithData(CFMutableDataRef data, CFStringRef type, unsigned long count, const void *options);
extern void CGImageDestinationAddImage(id dest, void *image, const void *properties);
extern bool CGImageDestinationFinalize(id dest);

// kCFNumberIntType = 9 ; kCTFontFormatOpenTypeTrueType = 2.
enum {
    kCFNumberIntTypeCompat = 9,
    kCTFontFormatOpenTypeTrueTypeCompat = 2,
    kCFStringEncodingUTF8Compat = 0x08000100
};

static const void *compat_CTFontDescriptorCopyAttribute(const void *descriptor, const void *attribute) {
    const void *value = CTFontDescriptorCopyAttribute(descriptor, attribute);
    if (value == 0 && attribute != 0) {
        if (CFEqual(attribute, kCTFontEnabledAttribute)) {
            // Les polices installées sont considérées comme activées.
            return kCFBooleanTrue;
        }
        if (CFEqual(attribute, kCTFontFormatAttribute)) {
            // Format OpenType TrueType, accepté par les applications pour les polices installées.
            int format = kCTFontFormatOpenTypeTrueTypeCompat;
            return CFNumberCreate(kCFAllocatorDefault, kCFNumberIntTypeCompat, &format);
        }
    }
    return value;
}

__attribute__((used)) static struct {
    const void *replacement;
    const void *replacee;
} _interpose_CTFontDescriptorCopyAttribute __attribute__((section("__DATA,__interpose"))) = {
    (const void *)&compat_CTFontDescriptorCopyAttribute,
    (const void *)&CTFontDescriptorCopyAttribute
};

@interface NSObject
- (id)autorelease;
- (id)retain;
- (void)release;
@end

@interface NSWindow : NSObject
@end

@implementation NSWindow (DarlingCompat)
- (void)setDepthLimit:(unsigned int)value {
    // Sans effet : évite l'arrêt sur méthode non implémentée de Cocotron.
    (void)value;
}
@end

// Fournit la capture bitmap manquante pour le contexte FreeType d'Onyx2D.
// La méthode abstraite O2Context lève une exception, ce qui fait échouer
// -[NSBitmapImageRep initWithFocusedViewRect:] utilisé par Qt/AppKit.
@interface O2Context_builtin_FT : NSObject
- (id)surface;
@end

@implementation O2Context_builtin_FT (DarlingCompat)
- (id)captureBitmapInRect:(NSRect)rect {
    id surface = [self surface];
    if (surface == 0) {
        return 0;
    }

    void *fullImage = O2SurfaceCreateImage(surface);
    if (fullImage == 0) {
        return 0;
    }

    void *image = CGImageCreateWithImageInRect(fullImage, rect);
    CGImageRelease(fullImage);
    if (image == 0) {
        return 0;
    }

    CFMutableDataRef data = CFDataCreateMutable(0, 0);
    if (data == 0) {
        CGImageRelease(image);
        return 0;
    }

    CFStringRef png = CFStringCreateWithCString(0, "public.png", kCFStringEncodingUTF8Compat);
    if (png == 0) {
        CFRelease(data);
        CGImageRelease(image);
        return 0;
    }

    id dest = CGImageDestinationCreateWithData(data, png, 1, 0);
    if (dest == 0) {
        CFRelease(png);
        CFRelease(data);
        CGImageRelease(image);
        return 0;
    }

    CGImageDestinationAddImage(dest, image, 0);
    bool ok = CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CFRelease(png);
    CGImageRelease(image);

    if (!ok) {
        CFRelease(data);
        return 0;
    }

    // Convention Cocoa : méthode sans copy/new/alloc -> objet autoreleased.
    return [(id)data autorelease];
}
@end
