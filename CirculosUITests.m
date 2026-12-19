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

#if defined(CIRCLE_PDF) && TARGET_OS_SIMULATOR
- (NSString *)controls:(XCUIApplication *)app {
    return [[app.debugDescription componentsSeparatedByString:@"\n"] componentsJoinedByString:@" "];
}

- (void)testPicker {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *pick = app.buttons[@"pick"];
    XCTAssertTrue([pick waitForExistenceWithTimeout:15]);
    [pick tap];
    // The two newest items on this new simulator are our imports. Their hashes
    // are checked after selection, independent of their relative order.
    XCUIElementQuery *grid = [app.images matchingIdentifier:@"PXGGridLayout-Info"];
    XCUIElement *second = [grid elementBoundByIndex:1];
    XCTAssertTrue([second waitForExistenceWithTimeout:20], @"Picker: %@", [self controls:app]);
    // PHPicker exposes AX images but routes touches through its parent scroll view.
    // Use current frames after the first-use privacy header has moved the grid.
    XCUIElement *header = [app.images matchingIdentifier:@"PickerOnboardingHeaderViewIcon"].firstMatch;
    XCTAssertTrue([header waitForExistenceWithTimeout:10]);
    XCUICoordinate *origin = [app coordinateWithNormalizedOffset:CGVectorMake(0, 0)];
    for (int i = 0; i < 2; i++) {
        CGRect frame = [grid elementBoundByIndex:i].frame;
        [[origin coordinateWithOffset:CGVectorMake(CGRectGetMidX(frame), CGRectGetMidY(frame))] tap];
    }
    XCUIElement *done = [app.navigationBars[@"Photos"].buttons matchingPredicate:
        [NSPredicate predicateWithFormat:@"label == 'Done' OR label BEGINSWITH 'Add'"]].firstMatch;
    XCTAssertTrue(done.exists && done.enabled, @"Selection: %@", [self controls:app]);
    [self shot:@"picker"];
    [done tap];
    XCUIElement *crop = app.images[@"crop"];
    XCTAssertTrue([crop waitForExistenceWithTimeout:15], @"%@ %@", pick.value, [self controls:app]);
    const unsigned red = 0xDC2828, green = 0x14B450, blue = 0x2846DC;
    const unsigned checks[][3] = {{red, green, blue}, {red, green, blue}, {green, green, green}, {green, blue, blue}};
    for (int i = 0; i < 4; i++) {
        if (i == 1) [app.buttons[@"rotate"] tap];
        if (i == 2) {
            [app.buttons[@"rotate"] tap];
            [crop pinchWithScale:2.6 velocity:1.5];
        }
        if (i == 3) {
            XCUICoordinate *start = [crop coordinateWithNormalizedOffset:CGVectorMake(0.86, 0.5)];
            [start pressForDuration:0.15 thenDragToCoordinate:[crop coordinateWithNormalizedOffset:CGVectorMake(0.14, 0.5)]];
        }
        UIImage *image = crop.screenshot.image;
        for (int j = 0; j < 3; j++) {
            CGFloat pos = 0.25 * (j + 1);
            [self checkImage:image x:i == 1 ? 0.5 : pos y:i == 1 ? pos : 0.5 rgb:checks[i][j]];
        }
        [self shot:@[@"upright", @"rotated", @"pinch", @"drag"][i]];
    }
    XCTAssertEqualObjects(crop.value, @"400 px / +200");
    XCUIElement *save = app.buttons[@"save"], *open = app.buttons[@"open"];
    [save tap];
    XCUIElement *local = [[app descendantsMatchingType:XCUIElementTypeAny] matchingPredicate:
        [NSPredicate predicateWithFormat:@"label == 'On My iPhone' OR identifier == 'On My iPhone'"]].firstMatch;
    XCTAssertTrue([local waitForExistenceWithTimeout:15], @"Save location: %@", [self controls:app]);
    if (local.elementType == XCUIElementTypeCell) [local tap];
    XCUIElement *confirm = app.buttons[@"Save"];
    XCTAssertTrue([confirm waitForExistenceWithTimeout:8], @"Save controls: %@", [self controls:app]);
    [self shot:@"destination"];
    [confirm tap];
    // The editor already exists behind Files. Wait for each delegate's result, not its view.
    XCUIElement *saved = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:
        @"identifier == 'save' AND value BEGINSWITH 'EXPORT '"]].firstMatch;
    XCTAssertTrue([saved waitForExistenceWithTimeout:15], @"Save result: %@", [self controls:app]);
    NSString *exported = saved.value;
    XCTAssertTrue([exported hasPrefix:@"EXPORT PASS file=CirculosLab.pdf sha256="], @"%@", exported);
    XCTAssertTrue(open.enabled && open.hittable, @"%@", [self controls:app]);
    [open tap];
    XCUIElement *doc = [[app descendantsMatchingType:XCUIElementTypeAny] matchingPredicate:
        [NSPredicate predicateWithFormat:@"label CONTAINS 'CirculosLab' OR identifier CONTAINS 'CirculosLab'"]].firstMatch;
    if (![doc waitForExistenceWithTimeout:4]) {
        XCUIElement *browse = app.buttons[@"Browse"];
        if (browse.exists) [browse tap];
        if (![doc waitForExistenceWithTimeout:2] && local.exists) [local tap];
    }
    XCTAssertTrue([doc waitForExistenceWithTimeout:10], @"Open controls: %@", [self controls:app]);
    [self shot:@"document"];
    [doc tap];
    XCUIElement *accept = app.buttons[@"Open"];
    if ([accept waitForExistenceWithTimeout:2]) [accept tap];
    XCUIElement *verified = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:
        @"identifier == 'open' AND value BEGINSWITH 'FILES '"]].firstMatch;
    XCTAssertTrue([verified waitForExistenceWithTimeout:15], @"Read result: %@", [self controls:app]);
    NSString *result = verified.value;
    XCTAssertTrue([result hasPrefix:@"FILES PASS SHEET PASS pages=2 count=9 "], @"%@ %@", result, [self controls:app]);
    XCTAssertTrue([result containsString:@"seq=ABABABABA"], @"%@", result);
    XCTAttachment *report = [XCTAttachment attachmentWithString:[NSString stringWithFormat:@"%@\n%@", exported, result]];
    report.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:report];
    [self shot:@"verified"];
}
#endif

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
