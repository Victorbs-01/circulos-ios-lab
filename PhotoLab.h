// IP40-IP41: synthetic lab photos read from the real Photos library (simulator only) and cropped with
// CGImage. LabA.png and LabB.png are imported with `simctl addmedia` into a fresh simulator.
#import <TargetConditionals.h>
#if TARGET_OS_SIMULATOR
#import <UIKit/UIKit.h>
#import <Photos/Photos.h>

#import <CommonCrypto/CommonDigest.h>

// Read only candidates of the fixture's dimensions. Photos may rename an import;
// match the original bytes to the digest supplied before the simulator build.
static UIImage *labPhotoOriginal(NSString *name, NSUInteger w, NSUInteger h, NSString **error) {
    PHFetchOptions *options = [PHFetchOptions new];
    options.predicate =
        [NSPredicate predicateWithFormat:@"pixelWidth == %d AND pixelHeight == %d", (int)w, (int)h];
    PHFetchResult<PHAsset *> *matches = [PHAsset fetchAssetsWithMediaType:PHAssetMediaTypeImage
                                                                  options:options];
    if (matches.count != 1) {
        *error = [NSString stringWithFormat:@"Fotos: %@ matches=%lu", name, (unsigned long)matches.count];
        return nil;
    }
    PHImageRequestOptions *o = [PHImageRequestOptions new];
    o.version = PHImageRequestOptionsVersionOriginal;
    o.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
    o.networkAccessAllowed = NO;
    o.synchronous = YES;
    __block UIImage *image = nil;
    __block NSString *err = nil;
    [[PHImageManager defaultManager]
        requestImageDataAndOrientationForAsset:matches.firstObject
                                       options:o
                                 resultHandler:^(NSData *data, NSString *uti,
                                                 CGImagePropertyOrientation orientation, NSDictionary *info) {
                                   unsigned char digest[CC_SHA256_DIGEST_LENGTH];
                                   CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
                                   NSString *hash = [[NSData dataWithBytes:digest length:sizeof digest]
                                       base64EncodedStringWithOptions:0];
                                   if (![hash isEqualToString:[NSBundle.mainBundle
                                                                  objectForInfoDictionaryKey:name]])
                                       err = [NSString
                                           stringWithFormat:@"Fotos: %@ original no coincide", name];
                                   else if (orientation != kCGImagePropertyOrientationUp)
                                       err = [NSString stringWithFormat:@"Fotos: %@ orientación %u", name,
                                                                        (unsigned)orientation];
                                   else
                                       image = [UIImage imageWithData:data scale:1];
                                 }];
    if (!image && !err)
        err = [NSString stringWithFormat:@"Fotos: %@ sin respuesta", name];
    *error = err;
    return image;
}

// Loads LabA.png (1200x800) and LabB.png (800x1200) originals; `done` runs on the main thread with a nil
// error on success.
static void loadLabPhotos(void (^done)(UIImage *a, UIImage *b, NSString *error)) {
    if (![NSBundle.mainBundle objectForInfoDictionaryKey:@"LabA"] ||
        ![NSBundle.mainBundle objectForInfoDictionaryKey:@"LabB"]) {
        done(nil, nil, @"Fotos: faltan las huellas del simulador");
        return;
    }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite handler:^(PHAuthorizationStatus s) {
      UIImage *a = nil, *b = nil;
      NSString *error = nil;
      if (s != PHAuthorizationStatusAuthorized)
          error = [NSString stringWithFormat:@"Fotos: sin autorización (%ld)", (long)s];
      else {
          a = labPhotoOriginal(@"LabA", 1200, 800, &error);
          if (!error)
              b = labPhotoOriginal(@"LabB", 800, 1200, &error);
      }
      if (error)
          a = b = nil;
      dispatch_async(dispatch_get_main_queue(), ^{
        done(a, b, error);
      });
    }];
}

// Centred square crop of side min(w,h)/zoom, centre moved `pan` original pixels to the right; no rescaling.
// Returns nil unless the source is an upright CGImage and the crop is whole-pixel and inside the image.
static UIImage *labCrop(UIImage *source, CGFloat zoom, CGFloat pan) {
    CGImageRef cg = source.CGImage;
    if (!cg || source.imageOrientation != UIImageOrientationUp || !(zoom >= 1))
        return nil;
    CGFloat w = CGImageGetWidth(cg), h = CGImageGetHeight(cg), side = MIN(w, h) / zoom;
    CGRect r = CGRectMake(w / 2 + pan - side / 2, (h - side) / 2, side, side);
    if (!CGRectEqualToRect(r, CGRectIntegral(r)) || !CGRectContainsRect(CGRectMake(0, 0, w, h), r))
        return nil;
    CGImageRef crop = CGImageCreateWithImageInRect(cg, r);
    if (!crop)
        return nil;
    UIImage *out = [UIImage imageWithCGImage:crop scale:1 orientation:UIImageOrientationUp];
    CGImageRelease(crop);
    return out;
}
#endif
