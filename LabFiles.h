// IP43-IP48: exports the 9-circle sheet through the system Files picker and verifies the copy reopened
// from Files (simulator only). Include after SheetPDF.h; the owner keeps a LabFiles in an ivar.
#import <TargetConditionals.h>
#if TARGET_OS_SIMULATOR
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CommonCrypto/CommonDigest.h>
#import "SheetPDF.h"

// Base64 SHA256 of the file at `url`, nil if unreadable.
static NSString *labFileDigest(NSURL *url) {
    NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:NULL];
    if (!data)
        return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    return [[NSData dataWithBytes:digest length:sizeof digest] base64EncodedStringWithOptions:0];
}

@interface LabFiles : NSObject <UIDocumentPickerDelegate>
- (void)exportFrom:(UIViewController *)host
             first:(UIImage *)a
            second:(UIImage *)b
              done:(void (^)(NSString *result))done;
- (void)openFrom:(UIViewController *)host done:(void (^)(NSString *result))done;
@end

@implementation LabFiles {
    void (^_done)(NSString *);
    NSURL *_source; // temporary CirculosLab.pdf while an export picker is up
    NSString *_digest; // SHA256 of the last exported sheet
}

- (void)finish:(NSString *)result {
    void (^done)(NSString *) = _done;
    _done = nil;
    done(result);
}

// Removes the export source and its private directory; NO if anything is left behind.
- (BOOL)dropSource {
    NSURL *dir = _source.URLByDeletingLastPathComponent;
    _source = nil;
    return !dir || [NSFileManager.defaultManager removeItemAtURL:dir error:NULL];
}

- (NSString *)busyFor:(UIViewController *)host {
    if (_done)
        return @"picker already open";
    if (!host.viewIfLoaded.window || host.presentedViewController)
        return @"host cannot present";
    return nil;
}

- (void)exportFrom:(UIViewController *)host
             first:(UIImage *)a
            second:(UIImage *)b
              done:(void (^)(NSString *result))done {
    NSString *busy = [self busyFor:host];
    if (busy) {
        done([@"EXPORT FAIL " stringByAppendingString:busy]);
        return;
    }
    NSURL *dir = [NSURL fileURLWithPath:[NSTemporaryDirectory()
                                            stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                            isDirectory:YES];
    NSError *err = nil;
    if (![NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:NO attributes:nil
                                                      error:&err]) {
        done([NSString stringWithFormat:@"EXPORT FAIL temp dir %@", err.localizedDescription]);
        return;
    }
    _source = [dir URLByAppendingPathComponent:@"CirculosLab.pdf" isDirectory:NO];
    NSString *fail = sheetPDFWrite(a, b, _source);
    if (fail) {
        done([NSString stringWithFormat:@"EXPORT FAIL %@%@", fail, [self dropSource] ? @"" : @" cleanup"]);
        return;
    }
    _done = [done copy];
    _digest = nil;
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForExportingURLs:@[ _source ] asCopy:YES];
    picker.delegate = self;
    [host presentViewController:picker animated:YES completion:nil];
}

- (void)openFrom:(UIViewController *)host done:(void (^)(NSString *result))done {
    NSString *busy = [self busyFor:host];
    if (!busy && !_digest)
        busy = @"nothing exported";
    if (busy) {
        done([@"FILES FAIL " stringByAppendingString:busy]);
        return;
    }
    _done = [done copy];
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypePDF ] asCopy:YES];
    picker.allowsMultipleSelection = NO;
    picker.delegate = self;
    [host presentViewController:picker animated:YES completion:nil];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    if (!_done)
        return;
    if (_source)
        [self finish:[self dropSource] ? @"EXPORT FAIL cancelled" : @"EXPORT FAIL cancelled cleanup"];
    else
        [self finish:@"FILES FAIL cancelled"];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    if (!_done)
        return;
    if (_source)
        [self exported:urls];
    else
        [self opened:urls];
}

// `urls` are the destinations Files wrote; the source is measured nowhere, only hashed then removed.
- (void)exported:(NSArray<NSURL *> *)urls {
    NSString *digest = labFileDigest(_source);
    BOOL cleaned = [self dropSource];
    NSString *fail = nil;
    if (urls.count != 1)
        fail = [NSString stringWithFormat:@"destinations=%lu", (unsigned long)urls.count];
    else if (!digest)
        fail = @"source unreadable";
    else if (!cleaned)
        fail = @"cleanup";
    else if (![urls.firstObject.pathExtension isEqualToString:@"pdf"])
        fail = [NSString stringWithFormat:@"destination %@", urls.firstObject.lastPathComponent];
    if (!fail) {
        NSURL *dest = urls.firstObject;
        BOOL scoped = [dest startAccessingSecurityScopedResource];
        NSNumber *ubiquitous = nil;
        [dest getResourceValue:&ubiquitous forKey:NSURLIsUbiquitousItemKey error:NULL];
        if (scoped)
            [dest stopAccessingSecurityScopedResource];
        if (ubiquitous.boolValue)
            fail = @"destination is iCloud";
    }
    if (fail) {
        [self finish:[@"EXPORT FAIL " stringByAppendingString:fail]];
        return;
    }
    _digest = digest;
    [self finish:[NSString stringWithFormat:@"EXPORT PASS file=%@ sha256=%@", urls.firstObject.lastPathComponent,
                                            digest]];
}

// Open-as-copy hands over a private copy in tmp; only that URL is read, then removed.
- (void)opened:(NSArray<NSURL *> *)urls {
    if (urls.count != 1) {
        [self finish:[NSString stringWithFormat:@"FILES FAIL picked=%lu", (unsigned long)urls.count]];
        return;
    }
    NSURL *url = urls.firstObject;
    NSString *tmp = [NSURL fileURLWithPath:NSTemporaryDirectory()].URLByResolvingSymlinksInPath.path;
    if (![url.URLByResolvingSymlinksInPath.path hasPrefix:[tmp stringByAppendingString:@"/"]]) {
        [self finish:[NSString stringWithFormat:@"FILES FAIL not a private copy %@", url.lastPathComponent]];
        return;
    }
    NSString *name = url.lastPathComponent, *fail = nil, *sheet = nil;
    NSString *digest = labFileDigest(url);
    if (!digest)
        fail = @"unreadable";
    else if (![digest isEqualToString:_digest])
        fail = @"digest mismatch";
    else
        sheet = sheetPDFMeasure(url);
    if (![NSFileManager.defaultManager removeItemAtURL:url error:NULL])
        fail = fail ?: @"cleanup";
    if (!fail && ![sheet hasPrefix:@"SHEET PASS "])
        fail = sheet;
    if (fail)
        [self finish:[NSString stringWithFormat:@"FILES FAIL %@ file=%@", fail, name]];
    else
        [self finish:[NSString stringWithFormat:@"FILES PASS %@ file=%@", sheet, name]];
}
@end
#endif
