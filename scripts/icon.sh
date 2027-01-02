#!/usr/bin/env bash
# Compiles packaging/AppIcon.icon into packaging/AppIcon.icns and packaging/Assets.car. Run it after changing the icon. Needs the full Xcode.
# actool always adds the icon as finished pictures, 2 MB of them, for a macOS that cannot draw it from its layers. Ours can, so they go
# again. Apple has no tool for that, only CoreUI, which is private. So this may stop working with a new macOS: then it fails, and changes
# nothing. The app itself does not use CoreUI.
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT

xcrun actool packaging/AppIcon.icon --compile "$work" --app-icon AppIcon --platform macosx \
    --minimum-deployment-target 26.0 --output-partial-info-plist "$work/Info.plist" >/dev/null

cat >"$work/thin.m" <<'OBJC'
#import <Foundation/Foundation.h>
#import <dlfcn.h>

@interface NSObject (CoreUI)
- (id)initWithPath:(NSString *)path forWriting:(BOOL)writing;
- (NSArray *)allAssetKeys;
- (NSData *)keyFormatData;
- (const uint16_t *)keyList;
- (NSData *)assetForKey:(NSData *)key;
- (void)removeAssetForKey:(NSData *)key;
- (BOOL)writeToDiskAndCompact:(BOOL)compact;
@end

int main(int count, char **arguments) {
    @autoreleasepool {
        dlopen("/System/Library/PrivateFrameworks/CoreUI.framework/CoreUI", RTLD_NOW);
        id storage = [[NSClassFromString(@"CUIMutableCommonAssetStorage") alloc] initWithPath:@(arguments[1]) forWriting:YES];
        // A tag, a version and a count, and then that many names of attributes. A key has a value for each of them, in this order.
        const uint32_t *format = [[storage keyFormatData] bytes];
        if (!format) return 1;
        NSUInteger removed = 0;
        for (id key in [[storage allAssetKeys] copy]) {
            NSMutableData *values = [NSMutableData dataWithLength:format[2] * sizeof(uint16_t)];
            for (const uint16_t *pair = [key keyList]; pair[0]; pair += 2)
                for (uint32_t i = 0; i < format[2]; i++)
                    if (format[3 + i] == pair[0]) ((uint16_t *)values.mutableBytes)[i] = pair[1];
            NSData *asset = [storage assetForKey:values];
            // The name of the file it was made from is in the header, 128 bytes long.
            if (asset.length < 168) continue;
            char name[129] = {0};
            memcpy(name, (const char *)asset.bytes + 40, 128);
            if (strncmp(name, "AppIcon", 7) || !strstr(name, ".png")) continue;
            [storage removeAssetForKey:values];
            removed++;
        }
        return removed && [storage writeToDiskAndCompact:YES] ? 0 : 1;
    }
}
OBJC
xcrun clang -fobjc-arc -framework Foundation "$work/thin.m" -o "$work/thin"
"$work/thin" "$work/Assets.car"

# Light, dark and tinted have to be there, and no picture.
kinds="$(xcrun assetutil --info "$work/Assets.car" | jq -r '.[].AssetType // empty')"
if [[ "$(grep -c '^IconImageStack$' <<<"$kinds")" != 3 ]] || grep -q '^Icon Image$' <<<"$kinds"; then
    echo "error: this is not the icon as layers only" >&2
    exit 1
fi
cp "$work/AppIcon.icns" "$work/Assets.car" packaging/
