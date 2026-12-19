// VP67: Círculos, lab-only single-screen badge prototype for the XR (iOS 15.4) and isim.
// UIKit + ARC. Only the Xcode probe enables the Rust-backed PDF measurement.
#import <UIKit/UIKit.h>
#import <QuartzCore/CALayer.h>
#ifdef CIRCLE_PDF
#import "CirclePDF.h"
#if TARGET_OS_SIMULATOR
#import "PhotoLab.h"
#import "SheetPDF.h"
#import "LabPicker.h"
#import "LabFiles.h"
#endif
#endif

static UIColor *rgb(unsigned v) {
    return [UIColor colorWithRed:(v >> 16) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}

enum { INK = 0x1C1830, MUTED = 0x8A84A0, PURPLE = 0x6D42DD, PURPLE_HALO = 0xE6DEFA, TEAL = 0x087D78, TEAL_HALO = 0xD2ECEA };

@interface Circulos : UIResponder <UIApplicationDelegate>
@property(strong, nonatomic) UIWindow *window;
@end

@implementation Circulos {
    UIView *root, *halo, *fill;
    UILabel *badge;
    UIButton *color, *plus;
    BOOL teal;
    long count;
#if defined(CIRCLE_PDF) && TARGET_OS_SIMULATOR
    UIImage *original, *second;
    UIImageView *preview;
    UIButton *zoom, *pan, *sheet;
    LabPicker *picker;
    LabFiles *files;
    UIButton *rotate, *reopen;
    CGFloat magnification, offset;
#endif
}

- (void)render {
    fill.backgroundColor = rgb(teal ? TEAL : PURPLE);
    halo.backgroundColor = rgb(teal ? TEAL_HALO : PURPLE_HALO);
    badge.text = [NSString stringWithFormat:@"Río %ld", count];
}

#if defined(CIRCLE_PDF) && TARGET_OS_SIMULATOR
// Keep the square crop symmetric around whole source pixels, including during the gesture.
- (void)updateCrop {
    CGFloat half = round(original.size.height / (2 * magnification));
    CGRect rect = CGRectMake(original.size.width / 2 + round(offset) - half,
                             original.size.height / 2 - half, 2 * half, 2 * half);
    CGImageRef cg = CGImageCreateWithImageInRect(original.CGImage, rect);
    preview.image = [UIImage imageWithCGImage:cg scale:1 orientation:preview.image.imageOrientation];
    CGImageRelease(cg);
    preview.accessibilityValue = [NSString stringWithFormat:@"%.0f px / %+.0f", 2 * half, offset];
}

- (void)pinchCrop:(UIPinchGestureRecognizer *)gesture {
    magnification = MAX(1, MIN(2, magnification * gesture.scale));
    gesture.scale = 1;
    [self updateCrop];
}

- (void)moveCrop:(UIPanGestureRecognizer *)gesture {
    CGFloat dx = [gesture translationInView:preview].x;
    CGFloat sourcePerPoint = original.size.height / (magnification * preview.bounds.size.width);
    offset = MAX(-200, MIN(200, offset - dx * sourcePerPoint));
    [gesture setTranslation:CGPointZero inView:preview];
    [self updateCrop];
}

- (void)showPhotos:(UIImage *)a second:(UIImage *)b {
    original = a;
    second = labCrop(b, 1, 0);
    UIView *home = root;
    root = [[UIView alloc] initWithFrame:home.bounds];
    root.backgroundColor = home.backgroundColor;
    root.accessibilityViewIsModal = YES;
    [home addSubview:root];

    CGFloat w = root.bounds.size.width, h = root.bounds.size.height;
    CGFloat d = MIN(300, MIN(w - 64, h - 386)), y = (h - d - 292) / 2;
    [self button:@"Volver" id:@"back" frame:CGRectMake(24, y, 100, 44) fill:PURPLE_HALO ink:INK];
    [self label:@"Fotos" frame:CGRectMake(24, y + 60, w - 48, 40) font:[UIFont boldSystemFontOfSize:32] color:INK];
    [self label:@"2 originales · 9 piezas de 56 mm" frame:CGRectMake(24, y + 104, w - 48, 22)
          font:[UIFont systemFontOfSize:16] color:INK];
    y += 146;
    preview = [[UIImageView alloc] initWithFrame:CGRectMake((w - d) / 2, y, d, d)];
    preview.layer.cornerRadius = d / 2;
    preview.clipsToBounds = YES;
    preview.isAccessibilityElement = YES;
    preview.accessibilityIdentifier = @"crop";
    preview.accessibilityLabel = @"Recorte centrado";
    if (!picker) preview.image = labCrop(a, 1, 0);
    [root addSubview:preview];
    y += d + 24;
    CGFloat half = (w - 60) / 2;
    if (picker) {
        files = [LabFiles new];
        magnification = 1;
        offset = 0;
        preview.userInteractionEnabled = YES;
        [preview addGestureRecognizer:[[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(pinchCrop:)]];
        UIPanGestureRecognizer *drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveCrop:)];
        drag.maximumNumberOfTouches = 1;
        [preview addGestureRecognizer:drag];
        [self updateCrop];
        rotate = [self button:@"Girar 90°" id:@"rotate" frame:CGRectMake(24, y, half, 50) fill:TEAL_HALO ink:INK];
        reopen = [self button:@"Abrir PDF" id:@"open" frame:CGRectMake(36 + half, y, half, 50) fill:PURPLE_HALO ink:INK];
        sheet = [self button:@"Guardar PDF" id:@"save" frame:CGRectMake(24, y + 62, w - 48, 54) fill:INK ink:0xFFFFFF];
        reopen.enabled = NO;
        reopen.alpha = 0.45;
        return;
    }
    zoom = [self button:@"Zoom 2×" id:@"zoom" frame:CGRectMake(24, y, half, 50) fill:TEAL_HALO ink:INK];
    pan = [self button:@"Mover +200 px" id:@"pan" frame:CGRectMake(36 + half, y, half, 50) fill:PURPLE_HALO ink:INK];
    sheet = [self button:@"Exportar PDF" id:@"sheet" frame:CGRectMake(24, y + 62, w - 48, 54) fill:INK ink:0xFFFFFF];
    pan.enabled = sheet.enabled = NO;
    pan.alpha = sheet.alpha = 0.45;
}
#endif

- (void)act:(UIButton *)sender {
#ifdef CIRCLE_PDF
#if TARGET_OS_SIMULATOR
    UIViewController *host = self.window.rootViewController;
    if ([sender.accessibilityIdentifier isEqualToString:@"pick"]) {
        picker = [LabPicker new];
        [picker presentFrom:host done:^(UIImage *a, UIImage *b, NSString *error) {
            sender.accessibilityValue = error;
            if (error) {
                self->picker = nil;
                [sender setTitle:@"Error" forState:UIControlStateNormal];
            } else [self showPhotos:a second:b];
        }];
        return;
    }
    if (sender == rotate) {
        BOOL turn = preview.image.imageOrientation == UIImageOrientationUp;
        preview.image = [UIImage imageWithCGImage:preview.image.CGImage scale:1
                                      orientation:turn ? UIImageOrientationRight : UIImageOrientationUp];
        [rotate setTitle:turn ? @"Deshacer" : @"Girar 90°" forState:UIControlStateNormal];
        return;
    }
    if (files && sender == sheet) {
        [files exportFrom:host first:preview.image second:second done:^(NSString *result) {
            sender.accessibilityValue = result;
            BOOL ok = [result hasPrefix:@"EXPORT PASS"];
            [sender setTitle:ok ? @"PDF guardado" : @"Error al guardar" forState:UIControlStateNormal];
            self->reopen.enabled = ok;
            self->reopen.alpha = ok ? 1 : 0.45;
        }];
        return;
    }
    if (sender == reopen) {
        [files openFrom:host done:^(NSString *result) {
            sender.accessibilityValue = result;
            [sender setTitle:[result hasPrefix:@"FILES PASS "] ? @"PDF verificado" : @"Error al abrir"
                    forState:UIControlStateNormal];
        }];
        return;
    }
    if ([sender.accessibilityIdentifier isEqualToString:@"photos"]) {
        sender.enabled = NO;
        loadLabPhotos(^(UIImage *a, UIImage *b, NSString *error) {
            sender.enabled = YES;
            sender.accessibilityValue = error;
            if (error) [sender setTitle:@"Error" forState:UIControlStateNormal];
            else [self showPhotos:a second:b];
        });
        return;
    }
    if ([sender.accessibilityIdentifier isEqualToString:@"back"]) {
        UIView *panel = root;
        root = panel.superview;
        [panel removeFromSuperview];
        original = second = nil;
        preview = nil;
        zoom = pan = sheet = nil;
        picker = nil;
        files = nil;
        rotate = reopen = nil;
        return;
    }
    if (sender == zoom || sender == pan) {
        preview.image = labCrop(original, 2, sender == pan ? 200 : 0);
        preview.accessibilityLabel = sender == pan ? @"Desplazado 200 px" : @"Zoom 2×";
        sender.enabled = NO;
        sender.alpha = 0.45;
        UIButton *next = sender == zoom ? pan : sheet;
        next.enabled = YES;
        next.alpha = 1;
        return;
    }
    if (sender == sheet) {
        NSString *result = sheetPDF(preview.image, second);
        sender.accessibilityValue = result;
        [sender setTitle:[result hasPrefix:@"SHEET PASS "] ? @"PDF 6 + 3 OK" : @"Error de PDF"
                forState:UIControlStateNormal];
        return;
    }
#endif
    if ([sender.accessibilityIdentifier isEqualToString:@"pdf"]) {
        NSString *result = circlePDF(fill.backgroundColor);
        sender.accessibilityValue = result;
        [sender setTitle:[result hasPrefix:@"PDF PASS "] ? @"PDF 56 mm OK" : @"PDF error"
                forState:UIControlStateNormal];
        return;
    }
#endif
    if (sender == color) teal = !teal;
    else if (sender == plus) count++;
    else { teal = NO; count = 7; }
    [self render];
}

- (UILabel *)label:(NSString *)text frame:(CGRect)frame font:(UIFont *)font color:(unsigned)ink {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.font = font;
    label.textColor = rgb(ink);
    [root addSubview:label];
    return label;
}

- (UIView *)box:(CGRect)frame radius:(CGFloat)radius {
    UIView *view = [[UIView alloc] initWithFrame:frame];
    view.layer.cornerRadius = radius;
    [root addSubview:view];
    return view;
}

- (UIButton *)button:(NSString *)title id:(NSString *)identifier frame:(CGRect)frame fill:(unsigned)bg ink:(unsigned)ink {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = frame;
    button.accessibilityIdentifier = identifier;
    button.backgroundColor = rgb(bg);
    button.layer.cornerRadius = 14;
    button.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:rgb(ink) forState:UIControlStateNormal];
    [button setTitleColor:rgb(MUTED) forState:UIControlStateHighlighted];
    [button addTarget:self action:@selector(act:) forControlEvents:UIControlEventTouchUpInside];
    [root addSubview:button];
    return button;
}

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    CGRect screen = [UIScreen mainScreen].bounds;
    CGFloat w = screen.size.width, h = screen.size.height;
    // Portrait only; reserve room for the notch before the window becomes visible.
    CGFloat top = h >= 812 ? 48 : 20, bottom = h >= 812 ? 34 : 0;
    CGFloat avail = h - top - bottom - 32, cw = w - 40;
    CGFloat fixed = 342; // header 104 + card chrome 72 + gap 24 + label 26 + buttons 116
    CGFloat d = MIN(260, MIN(cw - 40, avail - fixed));
    CGFloat y = top + 16 + MAX(0, (avail - fixed - d) / 2);

    self.window = [[UIWindow alloc] initWithFrame:screen];
    self.window.rootViewController = [UIViewController new];
    root = self.window.rootViewController.view;
    root.backgroundColor = rgb(0xF4F1FA);

    [self label:@"PROTOTIPO DE LABORATORIO" frame:CGRectMake(20, y, cw, 16) font:[UIFont boldSystemFontOfSize:12] color:PURPLE];
    [self label:@"Círculos" frame:CGRectMake(20, y + 22, cw, 40) font:[UIFont boldSystemFontOfSize:34] color:INK];
#if defined(CIRCLE_PDF) && TARGET_OS_SIMULATOR
    BOOL nativePicker = [NSBundle.mainBundle objectForInfoDictionaryKey:@"LabJ"] != nil;
    [self button:nativePicker ? @"Elegir" : @"Fotos" id:nativePicker ? @"pick" : @"photos"
           frame:CGRectMake(w - 122, y + 18, 102, 44) fill:TEAL_HALO ink:INK];
#endif
    [self label:@"Una insignia, tres acciones." frame:CGRectMake(20, y + 64, cw, 20) font:[UIFont systemFontOfSize:15] color:MUTED];
    y += 104;

    [self box:CGRectMake(20, y, cw, d + 72) radius:28].backgroundColor = [UIColor whiteColor];
    [self label:@"INSIGNIA" frame:CGRectMake(40, y + 20, cw - 40, 16) font:[UIFont boldSystemFontOfSize:12] color:MUTED];
#ifdef CIRCLE_PDF
    [self button:@"PDF 56 mm" id:@"pdf" frame:CGRectMake(w - 180, y + 6, 144, 44) fill:PURPLE_HALO ink:INK];
#endif
    halo = [self box:CGRectMake((w - d) / 2, y + 52, d, d) radius:d / 2];
    CGRect inner = CGRectInset(halo.frame, 16, 16);
    fill = [self box:inner radius:inner.size.width / 2];
    badge = [self label:@"" frame:inner font:[UIFont boldSystemFontOfSize:inner.size.width * 0.26] color:0xFFFFFF];
    badge.adjustsFontSizeToFitWidth = YES;
    badge.minimumScaleFactor = 0.5;
    badge.textAlignment = NSTextAlignmentCenter;
    badge.accessibilityIdentifier = @"badge";
    y += d + 96;

    [self label:@"ACCIONES" frame:CGRectMake(20, y, cw, 16) font:[UIFont boldSystemFontOfSize:12] color:MUTED];
    color = [self button:@"Cambiar color" id:@"color" frame:CGRectMake(20, y + 26, cw, 52) fill:INK ink:0xFFFFFF];
    CGFloat half = (cw - 12) / 2;
    plus = [self button:@"Sumar +1" id:@"plus" frame:CGRectMake(20, y + 90, half, 52) fill:PURPLE_HALO ink:INK];
    [self button:@"Reiniciar" id:@"reset" frame:CGRectMake(32 + half, y + 90, half, 52) fill:0xE9E7EF ink:INK];

    count = 7;
    [self render];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, @"Circulos");
    }
}
