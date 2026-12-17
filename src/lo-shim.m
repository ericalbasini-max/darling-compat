// Shim de compatibilité pour LibreOffice macOS sous Darling.
// Injecté via DYLD_INSERT_LIBRARIES par le lanceur libreoffice-darling.
//
// 1. CoreText de Darling renvoie NULL pour kCTFontEnabledAttribute et
//    kCTFontFormatAttribute. LibreOffice passe ensuite ce NULL à
//    CFNumberGetValue sans vérifier, ce qui provoque un SIGSEGV.
// 2. Cocotron (AppKit de Darling) n'implémente pas -[NSWindow setDepthLimit:] ;
//    LibreOffice l'appelle au démarrage de l'interface graphique.

extern _Bool CFEqual(const void *a, const void *b);
extern const void * const kCFAllocatorDefault;
extern const void * const kCFBooleanTrue;
extern const void * const kCTFontEnabledAttribute;
extern const void * const kCTFontFormatAttribute;
extern const void *CTFontDescriptorCopyAttribute(const void *descriptor, const void *attribute);
extern const void *CFNumberCreate(const void *allocator, int type, const void *valuePtr);

// kCFNumberIntType = 9 ; kCTFontFormatOpenTypeTrueType = 2.
enum {
    kCFNumberIntTypeCompat = 9,
    kCTFontFormatOpenTypeTrueTypeCompat = 2
};

static const void *lo_CTFontDescriptorCopyAttribute(const void *descriptor, const void *attribute) {
    const void *value = CTFontDescriptorCopyAttribute(descriptor, attribute);
    if (value == 0 && attribute != 0) {
        if (CFEqual(attribute, kCTFontEnabledAttribute)) {
            // Les polices installées sont considérées comme activées.
            return kCFBooleanTrue;
        }
        if (CFEqual(attribute, kCTFontFormatAttribute)) {
            // Format OpenType TrueType, accepté par LibreOffice pour les polices installées.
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
    (const void *)&lo_CTFontDescriptorCopyAttribute,
    (const void *)&CTFontDescriptorCopyAttribute
};

@interface NSObject
@end

@interface NSWindow : NSObject
@end

@implementation NSWindow (LOCompat)
- (void)setDepthLimit:(unsigned int)value {
    // Sans effet : évite l'arrêt sur méthode non implémentée de Cocotron.
    (void)value;
}
@end
