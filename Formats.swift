// Converts the synthetic LabA.png and LabB.png in $1 into LabJ.jpg (raw 800x1200, EXIF orientation 6,
// normalized 1200x800 equal to LabA) and LabH.heic (upright 800x1200 orange), then reopens and checks both.
// Usage: xcrun swift Formats.swift "$out"
import CoreGraphics
import Foundation
import ImageIO

func fail(_ message: String) -> Never {
    FileHandle.standardError.write("FORMATS FAIL: \(message)\n".data(using: .utf8)!)
    exit(1)
}

guard CommandLine.arguments.count == 2 else { fail("usage: Formats.swift <dir>") }
let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

struct RGBA {
    let width: Int, height: Int, bytes: [UInt8]
    init(_ image: CGImage) {
        let width = image.width, height = image.height
        self.width = width
        self.height = height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: srgb,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = data
    }
    // (x, y) with y = 0 at the top row.
    func pixel(_ x: Int, _ y: Int) -> [Int] {
        let i = (y * width + x) * 4
        return [Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2])]
    }
}

func source(_ name: String) -> CGImageSource {
    guard let src = CGImageSourceCreateWithURL(dir.appendingPathComponent(name) as CFURL, nil),
          CGImageSourceGetCount(src) == 1 else { fail("\(name) unreadable") }
    return src
}

func raw(_ src: CGImageSource, _ name: String) -> CGImage {
    guard let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("\(name) does not decode") }
    return image
}

// Decodes with the file's orientation applied, at full size.
func normalized(_ src: CGImageSource, _ name: String) -> CGImage {
    let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                    kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 1200]
    guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else {
        fail("\(name) does not normalize")
    }
    return image
}

func write(_ image: CGImage, _ name: String, _ type: String, _ properties: [CFString: Any]) {
    guard (CGImageDestinationCopyTypeIdentifiers() as! [String]).contains(type) else { fail("ImageIO cannot encode \(type)") }
    let data = CFDataCreateMutable(nil, 0)!
    guard let dest = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { fail("\(name) destination") }
    CGImageDestinationAddImage(dest, image, properties as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { fail("\(name) encode") }
    do { try (data as Data).write(to: dir.appendingPathComponent(name), options: .withoutOverwriting) }
    catch { fail("\(name) write: \(error.localizedDescription)") }
}

func describe(_ c: [Int]) -> String { String(format: "#%02X%02X%02X", c[0], c[1], c[2]) }

func expect(_ got: [Int], _ want: [Int], _ what: String, tolerance: Int) {
    guard zip(got, want).allSatisfy({ abs($0.0 - $0.1) <= tolerance }) else {
        fail("\(what) is \(describe(got)), expected \(describe(want)) ±\(tolerance)")
    }
}

let red = [0xDC, 0x28, 0x28], green = [0x14, 0xB4, 0x50], blue = [0x28, 0x46, 0xDC], orange = [0xF0, 0x8C, 0x14]
// Normalized x positions well inside each band (red < 480, green 480..719, blue >= 720).
let bands = [(120, red, "red"), (360, red, "red"), (540, green, "green"), (660, green, "green"),
             (840, blue, "blue"), (1080, blue, "blue")]
let rows = [40, 400, 760]

// Inputs.
let sourceA = raw(source("LabA.png"), "LabA.png")
let a = RGBA(sourceA)
guard a.width == 1200, a.height == 800 else { fail("LabA.png is \(a.width)x\(a.height), expected 1200x800") }
for (x, color, name) in bands { for y in rows { expect(a.pixel(x, y), color, "LabA.png \(name) at \(x),\(y)", tolerance: 0) } }
let b = raw(source("LabB.png"), "LabB.png")
guard b.width == 800, b.height == 1200 else { fail("LabB.png is \(b.width)x\(b.height), expected 800x1200") }
expect(RGBA(b).pixel(400, 600), orange, "LabB.png", tolerance: 0)

// Orientation 6 displays the stored pixels rotated 90° clockwise: stored (x, y) shows at (1199 - y, x).
// Rotate the source counterclockwise before attaching that tag.
let stored = CGContext(data: nil, width: 800, height: 1200, bitsPerComponent: 8, bytesPerRow: 0,
                       space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
stored.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 800, ty: 0))
stored.draw(sourceA, in: CGRect(x: 0, y: 0, width: 1200, height: 800))
write(stored.makeImage()!, "LabJ.jpg", "public.jpeg",
      [kCGImagePropertyOrientation: 6, kCGImageDestinationLossyCompressionQuality: 1.0])
write(b, "LabH.heic", "public.heic", [kCGImagePropertyOrientation: 1, kCGImageDestinationLossyCompressionQuality: 1.0])

// Reopen and verify the files as written.
let jpeg = source("LabJ.jpg")
guard CGImageSourceGetType(jpeg) as String? == "public.jpeg" else { fail("LabJ.jpg is not JPEG") }
let jp = CGImageSourceCopyPropertiesAtIndex(jpeg, 0, nil) as! [CFString: Any]
let jw = jp[kCGImagePropertyPixelWidth] as? Int, jh = jp[kCGImagePropertyPixelHeight] as? Int
let jo = jp[kCGImagePropertyOrientation] as? Int
let jtiff = (jp[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFOrientation] as? Int
guard jw == 800, jh == 1200 else { fail("LabJ.jpg stored \(jw ?? -1)x\(jh ?? -1), expected 800x1200") }
guard jo == 6, jtiff == 6 else { fail("LabJ.jpg orientation \(jo ?? -1)/TIFF \(jtiff ?? -1), expected 6") }
let jraw = RGBA(raw(jpeg, "LabJ.jpg"))
guard jraw.width == 800, jraw.height == 1200 else { fail("LabJ.jpg raw decode \(jraw.width)x\(jraw.height)") }
// Stored rows: top is normalized right (blue), bottom is normalized left (red).
expect(jraw.pixel(400, 1199 - 1080), blue, "LabJ.jpg stored top", tolerance: 12)
expect(jraw.pixel(400, 1199 - 120), red, "LabJ.jpg stored bottom", tolerance: 12)
let j = RGBA(normalized(jpeg, "LabJ.jpg"))
guard j.width == 1200, j.height == 800 else { fail("LabJ.jpg normalized \(j.width)x\(j.height), expected 1200x800") }
var seen: [String: [Int]] = [:]
for (x, color, name) in bands {
    for y in rows {
        let got = j.pixel(x, y)
        expect(got, color, "LabJ.jpg normalized \(name) at \(x),\(y)", tolerance: 12)
        seen[name] = seen[name] ?? got
    }
}

let heic = source("LabH.heic")
guard CGImageSourceGetType(heic) as String? == "public.heic" else { fail("LabH.heic is not HEIC") }
let hp = CGImageSourceCopyPropertiesAtIndex(heic, 0, nil) as! [CFString: Any]
let hw = hp[kCGImagePropertyPixelWidth] as? Int, hh = hp[kCGImagePropertyPixelHeight] as? Int
let ho = hp[kCGImagePropertyOrientation] as? Int ?? 1
guard hw == 800, hh == 1200 else { fail("LabH.heic stored \(hw ?? -1)x\(hh ?? -1), expected 800x1200") }
guard ho == 1 else { fail("LabH.heic orientation \(ho), expected 1") }
let h = RGBA(normalized(heic, "LabH.heic"))
guard h.width == 800, h.height == 1200 else { fail("LabH.heic normalized \(h.width)x\(h.height), expected 800x1200") }
for (x, y) in [(40, 40), (760, 40), (400, 600), (40, 1160), (760, 1160)] {
    expect(h.pixel(x, y), orange, "LabH.heic at \(x),\(y)", tolerance: 12)
}

func size(_ name: String) -> Int {
    (try? FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent(name).path)[.size] as? Int) ?? -1
}
print("FORMATS PASS LabJ.jpg type=public.jpeg bytes=\(size("LabJ.jpg")) stored=800x1200 orientation=6",
      "normalized=1200x800 red=\(describe(seen["red"]!)) green=\(describe(seen["green"]!)) blue=\(describe(seen["blue"]!))",
      "LabH.heic type=public.heic bytes=\(size("LabH.heic")) stored=800x1200 orientation=\(ho)",
      "orange=\(describe(h.pixel(400, 600)))")
