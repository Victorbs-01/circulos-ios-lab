// SheetPDF.h - synthetic A4 sheet of 9 circular photos (ABABABABA), self-validating.
#import <UIKit/UIKit.h>
#include <stdlib.h>
#include <limits.h>
#include <math.h>

extern double circle_points(double mm);
extern unsigned sheet_pages(unsigned count);
extern unsigned sheet_position(unsigned index, double *x_mm, double *y_mm);

// Independent expectations (not taken from Rust).
static const double kSheetPxPerMM = 12.0, kSheetDiaMM = 56.0;
static const double kSheetX[2] = {65.0, 145.0}, kSheetY[3] = {68.5, 148.5, 228.5};

static char sheetColor(const uint8_t *p) {
    static const int pal[4][3] = {
        {0x14, 0xB4, 0x50}, {0x28, 0x46, 0xDC}, {0xF0, 0x8C, 0x14}, {0xDC, 0x28, 0x28}};
    static const char names[4] = {'G', 'B', 'O', 'R'};
    for (int k = 0; k < 4; k++)
        if (abs(p[0] - pal[k][0]) < 40 && abs(p[1] - pal[k][1]) < 40 && abs(p[2] - pal[k][2]) < 40)
            return names[k];
    return '?';
}

static const unsigned kSheetCount = 9;

// Writes the 9-circle A4 sheet (ABABABABA) to `url`. Returns nil on success, otherwise a "SHEET FAIL"
// report with `url` already removed.
static NSString *sheetPDFWrite(UIImage *a, UIImage *b, NSURL *url) {
    if (!a || !b)
        return @"SHEET FAIL missing image";
    const unsigned count = kSheetCount;
    if (sheet_pages(count) != 2)
        return @"SHEET FAIL pagination";
    const double ptPerMM = 72.0 / 25.4;
    CGRect pageRect = CGRectMake(0, 0, 210 * ptPerMM, 297 * ptPerMM);
    UIGraphicsPDFRenderer *r = [[UIGraphicsPDFRenderer alloc] initWithBounds:pageRect];
    NSError *err = nil;
    BOOL ok = [r writePDFToURL:url
                   withActions:^(UIGraphicsPDFRendererContext *ctx) {
                     unsigned cur = UINT_MAX;
                     double d = circle_points(kSheetDiaMM);
                     for (unsigned i = 0; i < count; i++) {
                         double x = 0, y = 0;
                         unsigned pg = sheet_position(i, &x, &y);
                         if (pg != cur) {
                             [ctx beginPage];
                             cur = pg;
                         }
                         UIImage *img = (i % 2) ? b : a;
                         CGRect circle = CGRectMake(x * ptPerMM - d / 2, y * ptPerMM - d / 2, d, d);
                         CGContextSaveGState(ctx.CGContext);
                         [[UIBezierPath bezierPathWithOvalInRect:circle] addClip];
                         [img drawInRect:circle];
                         CGContextRestoreGState(ctx.CGContext);
                     }
                   }
                         error:&err];
    if (!ok) {
        [NSFileManager.defaultManager removeItemAtURL:url error:NULL];
        return [NSString stringWithFormat:@"SHEET FAIL generate %@", err.localizedDescription];
    }
    return nil;
}

// Rasterises the PDF at `url` and measures it; reads only `url` and never removes it.
static NSString *sheetPDFMeasure(NSURL *url) {
    const unsigned count = kSheetCount;
    const double ptPerMM = 72.0 / 25.4;
    NSMutableString *seq = [NSMutableString string];
    NSString *fail = nil;
    double dmin = 1e9, dmax = 0;
    size_t pages = 0;
    CGPDFDocumentRef doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)url);
    if (!doc)
        fail = @"cannot reopen pdf";
    else
        pages = CGPDFDocumentGetNumberOfPages(doc);
    if (!fail && pages != 2)
        fail = [NSString stringWithFormat:@"pages=%zu", pages];
    const double pxpt = kSheetPxPerMM / ptPerMM;
    const size_t W = (size_t)lround(210 * kSheetPxPerMM), H = (size_t)lround(297 * kSheetPxPerMM);
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    for (size_t pg = 1; !fail && pg <= pages; pg++)
        @autoreleasepool {
            CGPDFPageRef page = CGPDFDocumentGetPage(doc, pg);
            CGRect mb = CGPDFPageGetBoxRect(page, kCGPDFMediaBox);
            if (fabs(mb.size.width / ptPerMM - 210) > 0.3 || fabs(mb.size.height / ptPerMM - 297) > 0.3) {
                fail = [NSString stringWithFormat:@"page%zu not A4 %.1fx%.1fmm", pg, mb.size.width / ptPerMM,
                                                  mb.size.height / ptPerMM];
                break;
            }
            CGContextRef bm = CGBitmapContextCreate(NULL, W, H, 8, W * 4, cs, kCGImageAlphaNoneSkipLast);
            if (!bm) {
                fail = @"bitmap alloc";
                break;
            }
            CGContextSetRGBFillColor(bm, 1, 1, 1, 1);
            CGContextFillRect(bm, CGRectMake(0, 0, W, H));
            CGContextScaleCTM(bm, pxpt, pxpt);
            CGContextTranslateCTM(bm, -mb.origin.x, -mb.origin.y);
            CGContextDrawPDFPage(bm, page);
            const uint8_t *px = CGBitmapContextGetData(bm);
// Row 0 is the top of the page; ink = any clearly non-white pixel.
#define PX(x, y) (px + ((size_t)(y) * W + (size_t)(x)) * 4)
#define INK(x, y) (MIN(MIN(PX(x, y)[0], PX(x, y)[1]), PX(x, y)[2]) < 200)
            unsigned slots = pg == 1 ? 6 : 3;
            double rpx = kSheetDiaMM / 2 * kSheetPxPerMM;
            // Every ink pixel must lie inside an expected circle (covers empty slots and gaps).
            size_t stray = 0, area[6] = {0};
            const double halfPitch = (kSheetY[1] - kSheetY[0]) * kSheetPxPerMM / 2;
            for (size_t y = 0; y < H; y++)
                for (size_t x = 0; x < W; x++) {
                    if (!INK(x, y))
                        continue;
                    unsigned slot = (x >= W / 2) + 2 * ((y >= H / 2 - halfPitch) + (y >= H / 2 + halfPitch));
                    double dx = x + 0.5 - kSheetX[slot % 2] * kSheetPxPerMM;
                    double dy = y + 0.5 - kSheetY[slot / 2] * kSheetPxPerMM;
                    double limit = rpx + 0.3 * kSheetPxPerMM;
                    if (slot >= slots || dx * dx + dy * dy > limit * limit)
                        stray++;
                    else
                        area[slot]++;
                }
            if (stray)
                fail = [NSString stringWithFormat:@"page%zu stray ink px=%zu", pg, stray];
            for (unsigned s = 0; !fail && s < slots; s++) {
                long cx = lround(kSheetX[s % 2] * kSheetPxPerMM), cy = lround(kSheetY[s / 2] * kSheetPxPerMM);
                long l = cx, rr = cx, t = cy, bo = cy;
                while (l > 0 && INK(l - 1, cy))
                    l--;
                while (rr < (long)W - 1 && INK(rr + 1, cy))
                    rr++;
                while (t > 0 && INK(cx, t - 1))
                    t--;
                while (bo < (long)H - 1 && INK(cx, bo + 1))
                    bo++;
                double dh = (rr - l + 1) / kSheetPxPerMM, dv = (bo - t + 1) / kSheetPxPerMM;
                dmin = fmin(dmin, fmin(dh, dv));
                dmax = fmax(dmax, fmax(dh, dv));
                unsigned idx = (unsigned)(pg - 1) * 6 + s;
                if (fabs(dh - kSheetDiaMM) > 0.3 || fabs(dv - kSheetDiaMM) > 0.3) {
                    fail = [NSString stringWithFormat:@"slot%u diameter h=%.2f v=%.2f", idx, dh, dv];
                    break;
                }
                if (fabs((l + rr + 1) / 2.0 - cx) > 0.2 * kSheetPxPerMM ||
                    fabs((t + bo + 1) / 2.0 - cy) > 0.2 * kSheetPxPerMM) {
                    fail = [NSString stringWithFormat:@"slot%u off-center", idx];
                    break;
                }
                double ratio = area[s] / (M_PI * rpx * rpx);
                if (fabs(ratio - 1) > 0.01) {
                    fail = [NSString stringWithFormat:@"slot%u not circular area=%.3f", idx, ratio];
                    break;
                }
                char mid = sheetColor(PX(cx, cy)),
                     left = sheetColor(PX(lround(cx - 0.35 * kSheetDiaMM * kSheetPxPerMM), cy));
                char got = (mid == 'B' && left == 'G') ? 'A' : (mid == 'O' && left == 'O') ? 'B' : '?';
                [seq appendFormat:@"%c", got];
                if (got != ((idx % 2) ? 'B' : 'A')) {
                    fail = [NSString stringWithFormat:@"slot%u color mid=%c left15=%c", idx, mid, left];
                    break;
                }
            }
#undef INK
#undef PX
            CGContextRelease(bm);
        }
    CGColorSpaceRelease(cs);
    if (doc)
        CGPDFDocumentRelease(doc);
    if (!fail && seq.length != count)
        fail = [NSString stringWithFormat:@"count=%lu", (unsigned long)seq.length];
    if (fail)
        return [NSString stringWithFormat:@"SHEET FAIL %@ seq=%@", fail, seq.length ? seq : @"-"];
    return [NSString stringWithFormat:@"SHEET PASS pages=%zu count=%lu min=%.2fmm max=%.2fmm seq=%@", pages,
                                      (unsigned long)seq.length, dmin, dmax, seq];
}

static NSString *sheetPDF(UIImage *a, UIImage *b) {
    NSURL *url = [NSURL
        fileURLWithPath:[NSTemporaryDirectory()
                            stringByAppendingPathComponent:[NSString
                                                               stringWithFormat:@"sheet-%@.pdf",
                                                                                NSUUID.UUID.UUIDString]]];
    NSString *fail = sheetPDFWrite(a, b, url);
    if (fail)
        return fail;
    NSString *result = sheetPDFMeasure(url);
    if (![NSFileManager.defaultManager removeItemAtURL:url error:NULL])
        return @"SHEET FAIL cleanup";
    return result;
}
