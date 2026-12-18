// IP14-16: XCUITest for Círculos. Asserts the badge text per action and attaches a screenshot per state.
#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>

@interface CirculosUITests : XCTestCase
@end

@implementation CirculosUITests

// Sample the rendered fill above the text, not an accessibility hint about its color.
- (void)checkBadge:(XCUIElement *)badge teal:(BOOL)teal {
    UIImage *image = badge.screenshot.image;
    size_t x = CGImageGetWidth(image.CGImage) / 2, y = CGImageGetHeight(image.CGImage) / 5;
    CGImageRef sample = CGImageCreateWithImageInRect(image.CGImage, CGRectMake(x, y, 1, 1));
    unsigned char rgba[4] = {};
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(rgba, 1, 1, 8, 4, space, kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(ctx, CGRectMake(0, 0, 1, 1), sample);
    CGImageRelease(sample);
    CGContextRelease(ctx);
    CGColorSpaceRelease(space);
    XCTAssertEqualWithAccuracy((int)rgba[0], teal ? 8 : 109, 10);
    XCTAssertEqualWithAccuracy((int)rgba[1], teal ? 125 : 66, 10);
    XCTAssertEqualWithAccuracy((int)rgba[2], teal ? 120 : 221, 10);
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
        [self checkBadge:badge teal:![step[0] isEqual:@"start"] && ![step[0] isEqual:@"reset"]];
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
#endif
}
@end
