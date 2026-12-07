#!/usr/bin/env swift
import AppKit
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("ios/App/ReelDim/Assets.xcassets")

let triggerTexts: [(lang: String, text: String, rtl: Bool)] = [
    ("ko", "앱에서 알림을 수신할 때", false),
    ("en", "receives a notification", false),
    ("ja", "から通知を受信したとき", false),
    ("zh-Hans", "收到通知时", false),
    ("zh-Hant", "收到通知時", false),
    ("es", "recibe una notificación", false),
    ("pt-BR", "receber uma notificação", false),
    ("fr", "reçoit une notification", false),
    ("de", "eine Mitteilung erhält", false),
    ("it", "riceve una notifica", false),
    ("ru", "получает уведомление", false),
    ("id", "menerima pemberitahuan", false),
    ("hi", "से सूचना प्राप्त होने पर", false),
    ("ar", "عند تلقي إشعار من التطبيق", true),
    ("vi", "nhận được thông báo", false),
    ("th", "ได้รับการแจ้งเตือน", false),
    ("tr", "bildirim aldığında", false),
]

func loadCGImage(_ url: URL) -> CGImage {
    guard let img = NSImage(contentsOf: url),
          let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fatalError("Failed to load image at \(url.path)")
    }
    return cg
}

func makeBitmap(width: Int, height: Int) -> (NSBitmapImageRep, CGContext) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: width * 4,
        bitsPerPixel: 32
    ), let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Failed to create bitmap")
    }
    NSGraphicsContext.current = ctx
    return (rep, ctx.cgContext)
}

/// Crop using top-left coordinates on a `900x805` image.
func cropTop(_ img: CGImage, x: Int, yTop: Int, w: Int, h: Int) -> CGImage {
    let rect = CGRect(x: x, y: yTop, width: w, height: h)
    guard let cropped = img.cropping(to: rect) else {
        fatalError("Failed to crop \(rect)")
    }
    return cropped
}

func drawTop(_ ctx: CGContext, _ img: CGImage, x: CGFloat, yTop: CGFloat, w: CGFloat, h: CGFloat, canvasH: CGFloat) {
    let yBottom = canvasH - yTop - h
    ctx.draw(img, in: CGRect(x: x, y: yBottom, width: w, height: h))
}

func fillRectTop(_ ctx: CGContext, _ color: NSColor, x: CGFloat, yTop: CGFloat, w: CGFloat, h: CGFloat, canvasH: CGFloat) {
    ctx.saveGState()
    ctx.setFillColor(color.cgColor)
    ctx.fill(CGRect(x: x, y: canvasH - yTop - h, width: w, height: h))
    ctx.restoreGState()
}

func drawSymbol(name: String, pointSize: CGFloat, weight: NSFont.Weight, color: NSColor, inRectTop rectTop: CGRect, canvasH: CGFloat) {
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    guard let sym = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
        fatalError("Missing SF Symbol: \(name)")
    }
    let size = sym.size
    let drawRect = CGRect(
        x: rectTop.midX - size.width / 2,
        y: canvasH - rectTop.midY - size.height / 2,
        width: size.width,
        height: size.height
    )
    sym.draw(in: drawRect)
}

// Reuse exact [Instagram] [+] pills from guideSwitch_ko.jpg for crisp authentic Shortcuts styling.
let masterURL = assetsDir.appendingPathComponent("guideSwitch_ko.imageset/guideSwitch_ko.jpg")
let masterCG = loadCGImage(masterURL)
let pillsCrop = cropTop(masterCG, x: 148, yTop: 408, w: 380, h: 66)

let W = 900
let H = 894
let canvasBG = NSColor(red: 243.0 / 255.0, green: 242.0 / 255.0, blue: 247.0 / 255.0, alpha: 1.0)
let iosText = NSColor(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0, alpha: 1.0)
let iosBlue = NSColor(red: 0.0, green: 122.0 / 255.0, blue: 1.0, alpha: 1.0)
let coralRed = NSColor(red: 1.0, green: 59.0 / 255.0, blue: 48.0 / 255.0, alpha: 1.0)

for entry in triggerTexts {
    let srcURL = assetsDir.appendingPathComponent("guideSwitch_\(entry.lang).imageset/guideSwitch_\(entry.lang).jpg")
    let srcCG = loadCGImage(srcURL)
    let cardCrop = cropTop(srcCG, x: 0, yTop: 372, w: W, h: 430)

    let (rep, ctx) = makeBitmap(width: W, height: H)
    fillRectTop(ctx, canvasBG, x: 0, yTop: 0, w: CGFloat(W), h: CGFloat(H), canvasH: CGFloat(H))

    // Card 1 (Top): exact app open/close expanded card from reference.
    drawTop(ctx, cardCrop, x: 0, yTop: 12, w: CGFloat(W), h: 430, canvasH: CGFloat(H))

    // Card 2 (Bottom): duplicate expanded card frame, keeping divider + switches + orange highlight pixel-identical.
    drawTop(ctx, cardCrop, x: 0, yTop: 452, w: CGFloat(W), h: 430, canvasH: CGFloat(H))

    // Clear ONLY Card 2's inner trigger header area without clipping top-left rounded corner or touching (×) button at x=775.
    fillRectTop(ctx, .white, x: 68, yTop: 468, w: 704, h: 82, canvasH: CGFloat(H))
    fillRectTop(ctx, .white, x: 44, yTop: 550, w: 728, h: 102, canvasH: CGFloat(H))

    // Row 1 inside Card 2: coral-red Notification bell icon + [Instagram] [+] pills.
    let badgeRect = CGRect(x: 82, y: CGFloat(H) - 498 - 44, width: 44, height: 44)
    ctx.saveGState()
    let path = CGPath(roundedRect: badgeRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
    ctx.setFillColor(coralRed.cgColor)
    ctx.addPath(path)
    ctx.fillPath()
    ctx.restoreGState()
    drawSymbol(name: "bell.fill", pointSize: 22, weight: .semibold, color: .white, inRectTop: CGRect(x: 82, y: 498, width: 44, height: 44), canvasH: CGFloat(H))

    drawTop(ctx, pillsCrop, x: 142, yTop: 486, w: 380, h: 66, canvasH: CGFloat(H))

    // Row 2 inside Card 2: localized Notification trigger text + blue (v) chevron.
    let style = NSMutableParagraphStyle()
    style.alignment = entry.rtl ? .right : .left
    style.baseWritingDirection = entry.rtl ? .rightToLeft : .leftToRight

    var fontSize: CGFloat = 33.0
    var attr = NSAttributedString(
        string: entry.text,
        attributes: [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: iosText,
            .paragraphStyle: style,
        ]
    )
    while attr.size().width > 590 && fontSize > 24 {
        fontSize -= 1
        attr = NSAttributedString(
            string: entry.text,
            attributes: [
                .font: NSFont.systemFont(ofSize: fontSize, weight: .regular),
                .foregroundColor: iosText,
                .paragraphStyle: style,
            ]
        )
    }

    let textSize = attr.size()
    let rowMidYTop: CGFloat = 602
    let textYBottom = CGFloat(H) - rowMidYTop - textSize.height / 2
    let textX: CGFloat = entry.rtl ? (740 - textSize.width) : 84
    attr.draw(at: NSPoint(x: textX, y: textYBottom))

    let chevCenterXTop: CGFloat = entry.rtl ? (textX - 32) : (textX + textSize.width + 32)
    drawSymbol(
        name: "chevron.down.circle",
        pointSize: 38,
        weight: .regular,
        color: iosBlue,
        inRectTop: CGRect(x: chevCenterXTop - 24, y: rowMidYTop - 24, width: 48, height: 48),
        canvasH: CGFloat(H)
    )

    let outDir = assetsDir.appendingPathComponent("guideSwitchKeyword_\(entry.lang).imageset")
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    let outFile = outDir.appendingPathComponent("guideSwitchKeyword_\(entry.lang).jpg")
    guard let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) else {
        fatalError("Failed to encode JPEG for \(entry.lang)")
    }
    try jpg.write(to: outFile)

    let contents: [String: Any] = [
        "images": [["filename": "guideSwitchKeyword_\(entry.lang).jpg", "idiom": "universal"]],
        "info": ["author": "xcode", "version": 1],
    ]
    let jsonData = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    var jsonOut = jsonData
    jsonOut.append(Data("\n".utf8))
    try jsonOut.write(to: outDir.appendingPathComponent("Contents.json"))
    print("Generated guideSwitchKeyword_\(entry.lang).jpg (\(W)x\(H), fontSize=\(Int(fontSize)))")
}
