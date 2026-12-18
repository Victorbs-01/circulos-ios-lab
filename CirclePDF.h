// IP36: synthetic A4 PDF with one filled 56 mm circle, re-opened and measured by raster coverage.
#import <UIKit/UIKit.h>

extern double circle_points(double millimeters); // Rust: millimetres -> PDF points

static NSString *circlePDFCheck(UIColor *color, NSURL *url) {
    const double ptPerMm = 72 / 25.4, k = 10, tol = 0.3;
    const double w = 210 * ptPerMm, h = 297 * ptPerMm, d = circle_points(56);
    if (!(d > 0 && d < w)) return @"PDF error: diámetro";
    UIGraphicsPDFRenderer *pdf = [[UIGraphicsPDFRenderer alloc] initWithBounds:CGRectMake(0, 0, w, h)];
    if (![pdf writePDFToURL:url withActions:^(UIGraphicsPDFRendererContext *c) {
            [c beginPage];
            [color setFill];
            CGContextFillEllipseInRect(c.CGContext, CGRectMake((w - d) / 2, (h - d) / 2, d, d));
        } error:NULL])
        return @"PDF error: escritura";

    CGPDFDocumentRef doc = CGPDFDocumentCreateWithURL((__bridge CFURLRef)url);
    if (!doc) return @"PDF error: no se puede reabrir";
    size_t pages = CGPDFDocumentGetNumberOfPages(doc);
    CGPDFPageRef page = pages == 1 ? CGPDFDocumentGetPage(doc, 1) : NULL;
    CGRect box = page ? CGPDFPageGetBoxRect(page, kCGPDFMediaBox) : CGRectZero;
    double pw = box.size.width / ptPerMm, ph = box.size.height / ptPerMm;
    size_t W = (size_t)ceil(pw * k), H = (size_t)ceil(ph * k);
    CGContextRef ctx = NULL;
    NSString *res;
    if (!page) res = [NSString stringWithFormat:@"PDF error: %zu páginas", pages];
    else if (fabs(pw - 210) > tol || fabs(ph - 297) > tol || CGPDFPageGetRotationAngle(page))
        res = [NSString stringWithFormat:@"PDF error: página %.2f x %.2f mm", pw, ph];
    else {
        // Render the saved page, not the source shape. Both badge colors are dark on white.
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
        ctx = CGBitmapContextCreate(NULL, W, H, 8, 0, gray, kCGImageAlphaNone);
        CGColorSpaceRelease(gray);
        if (!ctx) {
            CGPDFDocumentRelease(doc);
            return @"PDF error: sin bitmap";
        }
        CGContextSetGrayFillColor(ctx, 1, 1);
        CGContextFillRect(ctx, CGRectMake(0, 0, W, H));
        CGContextScaleCTM(ctx, k / ptPerMm, k / ptPerMm);
        CGContextTranslateCTM(ctx, -box.origin.x, -box.origin.y);
        CGContextDrawPDFPage(ctx, page);
        const uint8_t *px = CGBitmapContextGetData(ctx);
        size_t bpr = CGBitmapContextGetBytesPerRow(ctx), across = 0, down = 0;
        for (size_t x = 0; x < W; x++) across += px[H / 2 * bpr + x] < 192;
        for (size_t y = 0; y < H; y++) down += px[y * bpr + W / 2] < 192;
        CGContextRelease(ctx);
        double dx = across / k, dy = down / k;
        NSString *status = fabs(dx - 56) <= tol && fabs(dy - 56) <= tol ? @"PASS" : @"FAIL";
        res = [NSString stringWithFormat:@"PDF %@ A4=%.2fx%.2f mm H=%.2f mm V=%.2f mm", status, pw, ph, dx, dy];
    }
    CGPDFDocumentRelease(doc);
    return res;
}

static NSString *circlePDF(UIColor *color) {
    NSString *name = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"pdf"];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    NSString *res = circlePDFCheck(color, url);
    if ([NSFileManager.defaultManager fileExistsAtPath:url.path] &&
        ![NSFileManager.defaultManager removeItemAtURL:url error:NULL]) return @"PDF error: limpieza";
    return res;
}
