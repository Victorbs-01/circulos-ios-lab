// IP43-IP48: the real system PHPicker (simulator only) returns the LabJ.jpg and LabH.heic originals imported with
// `simctl addmedia`. Bytes are matched to the SHA256 digests supplied before the build, then redrawn upright.
#import <TargetConditionals.h>
#if TARGET_OS_SIMULATOR
#import <UIKit/UIKit.h>
#import <PhotosUI/PhotosUI.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CommonCrypto/CommonDigest.h>

static NSString *labPickerDigest(NSData *data) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    return [[NSData dataWithBytes:digest length:sizeof digest] base64EncodedStringWithOptions:0];
}

// Decode the original at full size with its orientation applied; UI and PDF tests check the colors.
// LabJ: JPEG raw 800x1200 orientation 6 -> 1200x800 bands red x<480, green x<720, blue.
// LabH: HEIC raw 800x1200 orientation 1 -> 800x1200 orange.
static UIImage *labPickerNormalize(NSString *name, NSData *data, NSString **error) {
    const BOOL jpeg = [name isEqualToString:@"LabJ"];
    const size_t rw = 800, rh = 1200, W = jpeg ? rh : rw, H = jpeg ? rw : rh;
    NSString *uti = jpeg ? UTTypeJPEG.identifier : UTTypeHEIC.identifier;
    CGImageSourceRef src = CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL);
    if (!src) {
        *error = [NSString stringWithFormat:@"Picker: %@ ImageIO no lo abre", name];
        return nil;
    }
    NSString *type = [(__bridge NSString *)CGImageSourceGetType(src) copy];
    size_t count = CGImageSourceGetCount(src);
    NSDictionary *p = count ? CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL)) : nil;
    NSUInteger pw = [p[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntegerValue];
    NSUInteger ph = [p[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntegerValue];
    NSNumber *tag = p[(__bridge NSString *)kCGImagePropertyOrientation] ?: @1;
    if (![type isEqualToString:uti] || count != 1 || pw != rw || ph != rh || tag.intValue != (jpeg ? 6 : 1)) {
        *error = [NSString stringWithFormat:@"Picker: %@ %@ %lux%lu orientación %@", name, type,
                                            (unsigned long)pw, (unsigned long)ph, tag];
        CFRelease(src);
        return nil;
    }
    NSDictionary *options = @{(__bridge NSString *)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                              (__bridge NSString *)kCGImageSourceCreateThumbnailWithTransform: @YES,
                              (__bridge NSString *)kCGImageSourceThumbnailMaxPixelSize: @1200};
    CGImageRef upright = CGImageSourceCreateThumbnailAtIndex(src, 0, (__bridge CFDictionaryRef)options);
    CFRelease(src);
    if (!upright || CGImageGetWidth(upright) != W || CGImageGetHeight(upright) != H) {
        if (upright) CGImageRelease(upright);
        *error = [NSString stringWithFormat:@"Picker: %@ tamaño tras normalización", name];
        return nil;
    }
    UIImage *out = [UIImage imageWithCGImage:upright scale:1 orientation:UIImageOrientationUp];
    CGImageRelease(upright);
    return out;
}

// Parent keeps the instance alive until `done`, which runs once on the main thread:
// (upright LabJ, LabH, nil) on success, (nil, nil, diagnostic) on cancel or any failure.
@interface LabPicker : NSObject <PHPickerViewControllerDelegate>
- (void)presentFrom:(UIViewController *)host done:(void (^)(UIImage *a, UIImage *b, NSString *error))done;
@end

@implementation LabPicker {
    void (^_done)(UIImage *a, UIImage *b, NSString *error);
}

- (void)presentFrom:(UIViewController *)host done:(void (^)(UIImage *a, UIImage *b, NSString *error))done {
    if (_done) {
        done(nil, nil, @"Picker: ya presentado");
        return;
    }
    if (![NSBundle.mainBundle objectForInfoDictionaryKey:@"LabJ"] ||
        ![NSBundle.mainBundle objectForInfoDictionaryKey:@"LabH"]) {
        done(nil, nil, @"Picker: faltan las huellas del simulador");
        return;
    }
    // No photoLibrary: the picker runs out of process, without permission prompt or library access here.
    PHPickerConfiguration *c = [PHPickerConfiguration new];
    c.filter = PHPickerFilter.imagesFilter;
    c.selectionLimit = 2;
    c.preferredAssetRepresentationMode = PHPickerConfigurationAssetRepresentationModeCurrent;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:c];
    picker.delegate = self;
    _done = done;
    [host presentViewController:picker animated:YES completion:nil];
}

- (void)finishA:(UIImage *)a b:(UIImage *)b error:(NSString *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
      void (^done)(UIImage *, UIImage *, NSString *) = self->_done;
      self->_done = nil;
      if (error)
          done(nil, nil, error);
      else
          done(a, b, nil);
    });
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    if (results.count != 2) {
        [self finishA:nil
                    b:nil
                error:results.count ? [NSString stringWithFormat:@"Picker: %lu selecciones",
                                                                 (unsigned long)results.count]
                                    : @"Picker: cancelado"];
        return;
    }
    // Selection order is arbitrary: each original is identified by its digest.
    NSDictionary<NSString *, NSString *> *names = @{
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"LabJ"] : @"LabJ",
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"LabH"] : @"LabH"
    };
    NSMutableDictionary<NSString *, NSData *> *got = [NSMutableDictionary new];
    NSMutableArray<NSString *> *errors = [NSMutableArray new];
    dispatch_group_t group = dispatch_group_create();
    for (PHPickerResult *r in results) {
        NSItemProvider *provider = r.itemProvider;
        NSArray<NSString *> *types = provider.registeredTypeIdentifiers;
        // Current representation: ask for the stored container type, never a transcoded alternative.
        NSString *heic = nil, *jpeg = nil;
        for (NSString *t in types) {
            UTType *u = [UTType typeWithIdentifier:t];
            if (!heic && [u conformsToType:UTTypeHEIC])
                heic = t;
            if (!jpeg && [u conformsToType:UTTypeJPEG])
                jpeg = t;
        }
        NSString *type = heic ?: jpeg;
        if (!type) {
            @synchronized(got) {
                [errors addObject:[NSString stringWithFormat:@"tipos %@", [types componentsJoinedByString:@","]]];
            }
            continue;
        }
        dispatch_group_enter(group);
        [provider loadDataRepresentationForTypeIdentifier:type
                                        completionHandler:^(NSData *data, NSError *error) {
                                          NSString *name = data ? names[labPickerDigest(data)] : nil;
                                          @synchronized(got) {
                                              if (!name)
                                                  [errors addObject:[NSString
                                                                        stringWithFormat:@"%@ %lu B no coincide %@",
                                                                                         type,
                                                                                         (unsigned long)data.length,
                                                                                         error.localizedDescription
                                                                                             ?: @""]];
                                              else if (got[name])
                                                  [errors addObject:[NSString
                                                                        stringWithFormat:@"%@ repetido", name]];
                                              else
                                                  got[name] = data;
                                          }
                                          dispatch_group_leave(group);
                                        }];
    }
    dispatch_group_notify(group, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      NSString *error =
          errors.count ? [@"Picker: " stringByAppendingString:[errors componentsJoinedByString:@"; "]] : nil;
      UIImage *a = error ? nil : labPickerNormalize(@"LabJ", got[@"LabJ"], &error);
      UIImage *b = error ? nil : labPickerNormalize(@"LabH", got[@"LabH"], &error);
      [self finishA:a b:b error:error];
    });
}
@end
#endif
