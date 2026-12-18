// IP14-16: XCUITest for Círculos. Asserts the badge text per action and attaches a screenshot per state.
#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>

@interface CirculosUITests : XCTestCase
@end

@implementation CirculosUITests

// Sample the rendered fill above the text, not an accessibility hint about its color.
- (void)checkImage:(UIImage *)image x:(CGFloat)u y:(CGFloat)v rgb:(unsigned)color {
    size_t x = CGImageGetWidth(image.CGImage) * u, y = CGImageGetHeight(image.CGImage) * v;
    CGImageRef sample = CGImageCreateWithImageInRect(image.CGImage, CGRectMake(x, y, 1, 1));
    unsigned char rgba[4] = {};
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(rgba, 1, 1, 8, 4, space, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), sample);
    CGImageRelease(sample);
    CGContextRelease(ctx);
    CGColorSpaceRelease(space);
    for (int i = 0; i < 3; i++)
        XCTAssertEqualWithAccuracy((int)rgba[i], (int)((color >> (16 - 8 * i)) & 255), 10);
}

- (void)shot:(NSString *)name {
    XCTAttachment *attachment = [XCTAttachment attachmentWithScreenshot:[XCUIScreen mainScreen].screenshot];
    attachment.name = name;
    attachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:attachment];
}

- (void)testActions {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *badge = app.staticTexts[@"badge"];
    XCTAssertTrue([badge waitForExistenceWithTimeout:10]);
    NSArray *steps = @[@[@"start", @"", @"Río 7"], @[@"color", @"color", @"Río 7"], @[@"plus1", @"plus", @"Río 8"],
                       @[@"plus2", @"plus", @"Río 9"], @[@"reset", @"reset", @"Río 7"]];
    for (NSArray *step in steps) {
        if ([step[1] length]) [app.buttons[step[1]] tap];
        XCTAssertEqualObjects(badge.label, step[2], @"%@", step[0]);
        BOOL teal = ![step[0] isEqual:@"start"] && ![step[0] isEqual:@"reset"];
        [self checkImage:badge.screenshot.image x:0.5 y:0.2 rgb:teal ? 0x087D78 : 0x6D42DD];
        [self shot:step[0]];
    }
#ifdef CIRCLE_PDF
    XCUIElement *pdf = app.buttons[@"pdf"];
    [pdf tap];
    NSString *result = pdf.value;
    XCTAssertEqualObjects(pdf.label, @"PDF 56 mm OK", @"%@", result);
    XCTAssertTrue([result hasPrefix:@"PDF PASS "], @"%@", result);
    XCTAttachment *report = [XCTAttachment attachmentWithString:result];
    report.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:report];
    [self shot:@"pdf"];

#if TARGET_OS_SIMULATOR
    XCUIElement *photos = app.buttons[@"photos"], *crop = app.images[@"crop"];
    [photos tap];
    XCUIApplication *system = [[XCUIApplication alloc] initWithBundleIdentifier:@"com.apple.springboard"];
    XCUIElement *allow = system.buttons[@"Allow Full Access"];
    XCTAssertTrue([allow waitForExistenceWithTimeout:20], @"Photos permission: %@", system.alerts.debugDescription);
    [allow tap];
    XCTAssertTrue([crop waitForExistenceWithTimeout:15], @"%@", photos.value);
    const unsigned red = 0xDC2828, green = 0x14B450, blue = 0x2846DC;
    const unsigned expected[][3] = {{red, green, blue}, {green, green, green}, {green, blue, blue}};
    for (int i = 0; i < 3; i++) {
        if (i == 1) [app.buttons[@"zoom"] tap];
        if (i == 2) [app.buttons[@"pan"] tap];
        UIImage *image = crop.screenshot.image;
        for (int j = 0; j < 3; j++)
            [self checkImage:image x:0.25 * (j + 1) y:0.5 rgb:expected[i][j]];
        [self shot:@[@"crop", @"zoom", @"pan"][i]];
    }
    XCUIElement *sheet = app.buttons[@"sheet"];
    [sheet tap];
    NSString *summary = sheet.value;
    XCTAssertEqualObjects(sheet.label, @"PDF 6 + 3 OK", @"%@", summary);
    XCTAssertTrue([summary hasPrefix:@"SHEET PASS pages=2 count=9 "], @"%@", summary);
    XCTAssertTrue([summary hasSuffix:@"seq=ABABABABA"], @"%@", summary);
    XCTAttachment *sheetReport = [XCTAttachment attachmentWithString:summary];
    sheetReport.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:sheetReport];
    [self shot:@"sheet"];
    [app.buttons[@"back"] tap];
    XCTAssertEqualObjects(badge.label, @"Río 7");
#endif
#endif
}
@end
