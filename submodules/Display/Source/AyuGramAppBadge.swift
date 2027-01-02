import SGSimpleSettings
import UIKit

enum AyuGramAppBadgeHooks {
    static var studioImage: (String) -> UIImage? = { _ in nil }
    static var recolor: (UIImage, String) -> UIImage? = { _, _ in nil }
}

/// The Newgram mark on its 512-point canvas: two upright bars and the diagonal between them.
/// The diagonal comes first, so the bars are drawn over its ends.
func ayuMarkPaths(in rect: CGRect) -> [UIBezierPath] {
    let scale = min(rect.width / 264.0, rect.height / 296.0)
    let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY).scaledBy(x: scale, y: scale).translatedBy(x: -256.0, y: -256.0)
    let diagonal = UIBezierPath()
    diagonal.move(to: CGPoint(x: 177.1, y: 144.0))
    diagonal.addLine(to: CGPoint(x: 377.1, y: 320.0))
    diagonal.addLine(to: CGPoint(x: 334.9, y: 368.0))
    diagonal.addLine(to: CGPoint(x: 134.9, y: 192.0))
    diagonal.close()
    let left = UIBezierPath(roundedRect: CGRect(x: 124.0, y: 136.0, width: 64.0, height: 268.0), cornerRadius: 32.0)
    let right = UIBezierPath(roundedRect: CGRect(x: 324.0, y: 108.0, width: 64.0, height: 268.0), cornerRadius: 32.0)
    let paths = [diagonal, left, right]
    for path in paths {
        path.apply(transform)
    }
    return paths
}

private func ayuMix(_ a: UIColor, _ b: UIColor) -> UIColor {
    var r1: CGFloat = 0.0
    var g1: CGFloat = 0.0
    var b1: CGFloat = 0.0
    var a1: CGFloat = 0.0
    var r2: CGFloat = 0.0
    var g2: CGFloat = 0.0
    var b2: CGFloat = 0.0
    var a2: CGFloat = 0.0
    a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
    b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
    return UIColor(red: (r1 + r2) / 2.0, green: (g1 + g2) / 2.0, blue: (b1 + b2) / 2.0, alpha: (a1 + a2) / 2.0)
}

func ayuPlane(_ rect: CGRect, foreground: UIColor, secondary: UIColor) {
    guard let context = UIGraphicsGetCurrentContext() else {
        return
    }
    let paths = ayuMarkPaths(in: rect)
    let colors = [ayuMix(foreground, secondary), foreground, foreground]
    // The parts overlap, so a see-through mark is drawn solid and faded as a whole.
    var alpha: CGFloat = 1.0
    foreground.getRed(nil, green: nil, blue: nil, alpha: &alpha)
    context.saveGState()
    context.setAlpha(alpha)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    for (path, color) in zip(paths, colors) {
        color.withAlphaComponent(1.0).setFill()
        path.fill()
    }
    context.endTransparencyLayer()
    context.restoreGState()
}

private let ayuIconTop = UIColor(red: 123.0 / 255.0, green: 63.0 / 255.0, blue: 242.0 / 255.0, alpha: 1.0)
private let ayuIconBottom = UIColor(red: 1.0, green: 92.0 / 255.0, blue: 122.0 / 255.0, alpha: 1.0)

public func ayuDrawAppIcon(_ rect: CGRect, cornerRadius: CGFloat) {
    guard let context = UIGraphicsGetCurrentContext() else {
        return
    }
    context.saveGState()
    UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()
    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [ayuIconTop.cgColor, ayuIconBottom.cgColor] as CFArray, locations: nil) {
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
    }
    context.restoreGState()
    ayuPlane(rect.insetBy(dx: rect.width * 0.21, dy: rect.height * 0.21), foreground: .white, secondary: UIColor(red: 0.86, green: 0.80, blue: 1.0, alpha: 1.0))
}

private func newgramTileBadge(top: UIColor, bottom: UIColor) -> UIImage {
    return UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { context in
        let rect = CGRect(x: 2.0, y: 2.0, width: 18.0, height: 18.0)
        context.cgContext.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: 5.5).addClip()
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray, locations: nil) {
            context.cgContext.drawLinearGradient(gradient, start: rect.origin, end: CGPoint(x: rect.maxX, y: rect.maxY), options: [])
        }
        context.cgContext.restoreGState()
        ayuPlane(rect.insetBy(dx: 4.0, dy: 4.0), foreground: .white, secondary: .white)
    }
}

private let newgramOwnerBadge = newgramTileBadge(top: UIColor(red: 245.0 / 255.0, green: 158.0 / 255.0, blue: 11.0 / 255.0, alpha: 1.0), bottom: UIColor(red: 234.0 / 255.0, green: 88.0 / 255.0, blue: 12.0 / 255.0, alpha: 1.0))
private let newgramMemberBadge = newgramTileBadge(top: ayuIconTop, bottom: ayuIconBottom)

/// The same tiles as in Newgram Desktop: orange for the owner, the colors of the icon for everyone else.
public func ayuGramOwnerBadgeImage() -> UIImage {
    return newgramOwnerBadge
}

public func ayuGramChannelBadgeImage() -> UIImage {
    return ayuSealBadgeImage(fill: UIColor(red: 0.90, green: 0.18, blue: 0.20, alpha: 1), secondary: UIColor(red: 1, green: 0.78, blue: 0.78, alpha: 1))
}

private func ayuSealBadgeImage(fill: UIColor, secondary: UIColor) -> UIImage {
    return UIGraphicsImageRenderer(size: CGSize(width: 22, height: 22)).image { _ in
        let seal = UIBezierPath()
        for index in 0 ..< 32 {
            let angle = CGFloat(index) * .pi / 16 - .pi / 2
            let radius: CGFloat = index % 2 == 0 ? 10.8 : 9.6
            let point = CGPoint(x: 11 + cos(angle) * radius, y: 11 + sin(angle) * radius)
            if index == 0 { seal.move(to: point) } else { seal.addLine(to: point) }
        }
        seal.close()
        fill.setFill()
        seal.fill()
        ayuPlane(CGRect(x: 4.5, y: 4.2, width: 13, height: 13), foreground: .white, secondary: secondary)
    }
}

private func ayuBadgeColor(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> UIColor {
    return UIColor(red: red, green: green, blue: blue, alpha: alpha)
}

private struct AyuBadgeStyle {
    var colors: [UIColor]
    var foreground: UIColor
    var secondary: UIColor
    var text: UIColor
    var watermark: CGFloat
    var dots: [UIColor]
    var dotRadius: ClosedRange<CGFloat>
    var dotCount: Int
    var glow: UIColor?
}

private let ayuBadgeIconColors: [String: (String, String, String)] = [
    "AyuClassic": ("7B3FF2", "FF5C7A", "FFFFFF"),
    "AyuPurple": ("5B2BD9", "B57BFF", "FFFFFF"),
    "AyuRed": ("C81E3A", "FF6B4A", "FFFFFF"),
    "AyuWhite": ("FFFFFF", "ECE8F6", "7B3FF2"),
    "AyuMono": ("1C1C20", "3A3A42", "FF7C95"),
    "AyuSunset": ("FF512F", "F09819", "FFFFFF"),
    "AyuNeon": ("0B0B14", "1A1030", "39FFB0"),
    "AyuGlass": ("9FB8D8", "DCE9F7", "FFFFFF"),
    "AyuGold": ("A8741A", "F7D774", "FFFFFF"),
    "AyuWinter": ("4F9BE8", "D6F0FF", "FFFFFF"),
    "AyuOcean": ("0A3D91", "12B5CB", "FFFFFF"),
    "AyuSakura": ("F48FB1", "FFD6E4", "A3265A"),
    "AyuTerminal": ("050805", "0C1A0E", "35E06A"),
    "AyuFire": ("8E0E00", "FF7A18", "FFFFFF"),
    "AyuHolo": ("8EC5FC", "E0C3FC", "4A2FA0"),
    "AyuCarbon": ("17181C", "2E3138", "D9DCE3"),
    "AyuGhost": ("3B3F5C", "8E95C4", "FFFFFF"),
    "AyuBlueprint": ("0E3A7B", "1F5BB5", "CFE3FF"),
    "AyuPixel": ("2B2D7C", "6E44FF", "7CF5FF"),
    "AyuArrowWhitePurple": ("F3EDFF", "E2D6FF", "7B3FF2"),
    "AyuArrowWhiteRed": ("FFF1F1", "FFE0DE", "C81E3A"),
    "AyuArrowSunset": ("7B3FF2", "FF9A3C", "FFFFFF"),
    "AyuArrowAurora": ("00C9A7", "845EC2", "FFFFFF"),
    "AyuArrowNeon": ("14001F", "2B0A4A", "FF3DF2"),
    "AyuArrowChrome": ("8A8F98", "E4E7EC", "22252B"),
    "AyuArrowGlass": ("B8C6DB", "F5F7FA", "3A4A63"),
    "AyuArrowHolo": ("FBC2EB", "A6C1EE", "3E2C8A"),
    "AyuArrowWinter": ("1E3C72", "7FB2F0", "FFFFFF"),
    "AyuArrowCarbon": ("0F1013", "24262C", "8AB4FF"),
    "AyuArrowTerminal": ("0A0A0A", "1A1A1A", "FFB000"),
    "AyuArrowPixel": ("00343B", "00A7A0", "F5FF7C"),
    "AyuArrowOrange": ("F05A1E", "FFB62E", "FFFFFF"),
    "AyuArrowAmber": ("E08A00", "FFD54A", "FFFFFF"),
    "AyuArrowLime": ("5E9E12", "C2E94B", "FFFFFF"),
    "AyuArrowEmerald": ("0B8F5A", "6FD94E", "FFFFFF"),
    "AyuArrowTeal": ("00796B", "3FD0BE", "FFFFFF"),
    "AyuArrowSky": ("1483D6", "7ED0FF", "FFFFFF"),
    "AyuArrowBlue": ("1F5BE0", "35C3F3", "FFFFFF"),
    "AyuArrowIndigo": ("2F2FA8", "7A86FF", "FFFFFF"),
    "AyuArrowMagenta": ("A3149C", "FF6BE0", "FFFFFF"),
    "AyuArrowPink": ("D62A8C", "FF9AC4", "FFFFFF"),
    "AyuArrowCrimson": ("8B0F2A", "E8415F", "FFFFFF"),
    "AyuArrowGraphite": ("3A3D44", "7A7F8A", "FFFFFF"),
    "AyuArrowBlack": ("000000", "1A1A1D", "FFFFFF"),
    "SGDefault": ("7B3FF2", "FF5C7A", "FFFFFF"),
    "SGBlack": ("3A3A3A", "000000", "FFFFFF"),
    "SGLegacy": ("4596EB", "2F3E9E", "FFFFFF"),
    "SGInverted": ("FFFFFF", "F2EEFF", "7B3FF2"),
    "SGWhite": ("FFFFFF", "F4F4F4", "111111"),
    "SGNight": ("1A1F5C", "070A1F", "FFFFFF"),
    "SGSky": ("5AB2FF", "1455D9", "FFFFFF"),
    "SGTitanium": ("5B5F66", "16171A", "FFFFFF"),
    "SGPro": ("5B2BFF", "FF7A1A", "FFFFFF"),
    "SGDay": ("FBF7FF", "D9CCFF", "8B5CF6"),
    "SGGold": ("5A4315", "0D0A04", "E9C46A"),
    "SGDucky": ("FFE14A", "FFB800", "3B2500"),
    "SGNeon": ("7A1F5C", "12030F", "FFD9F6"),
    "SGNeonBlue": ("0FA3D6", "07135E", "FFFFFF"),
    "SGGlass": ("FF6A3D", "1C0A05", "FFFFFF"),
    "SGSparkling": ("4A35E8", "0B0733", "FFFFFF"),
    "SGBeta": ("2FA8FF", "0A5BE0", "FFFFFF"),
    "BlueIcon": ("2AABEE", "229ED9", "FFFFFF"),
    "BlueClassicIcon": ("37BBFE", "007DBB", "FFFFFF"),
    "BlueFilledIcon": ("EAF6FF", "D5ECFF", "1E96F0"),
    "BlackIcon": ("4B535C", "1B1D20", "FFFFFF"),
    "BlackClassicIcon": ("34373D", "1C1E22", "FFFFFF"),
    "BlackFilledIcon": ("26282D", "0B0B0D", "FFFFFF"),
    "WhiteFilledIcon": ("FFFFFF", "F6F1DE", "D9A300"),
    "New1": ("FF7A8A", "3A8BFF", "FFFFFF"),
    "New2": ("3CDB6A", "1289FF", "FFFFFF"),
    "Premium": ("F05BC8", "6C8CFF", "FFFFFF"),
    "PremiumBlack": ("1B2A3D", "0B111A", "FFFFFF"),
    "PremiumTurbo": ("4DD0FF", "7A5CFF", "FFFFFF")
]

private func ayuBadgeStyle(_ name: String) -> AyuBadgeStyle {
    switch name {
    case "SkyAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(0.25, 0.42, 0.97), ayuBadgeColor(0.36, 0.62, 1.0)], foreground: .white, secondary: ayuBadgeColor(0.80, 0.88, 1), text: .white, watermark: 0.12, dots: [], dotRadius: 0 ... 0, dotCount: 0, glow: ayuBadgeColor(1, 1, 1, 0.22))
    case "NightAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(0.04, 0.05, 0.18), ayuBadgeColor(0.10, 0.12, 0.32)], foreground: ayuBadgeColor(0.64, 0.52, 1), secondary: ayuBadgeColor(1, 0.56, 0.82), text: .white, watermark: 0, dots: [ayuBadgeColor(1, 1, 1, 0.75), ayuBadgeColor(1, 0.60, 0.85, 0.8), ayuBadgeColor(0.65, 0.60, 1, 0.8)], dotRadius: 0.3 ... 0.7, dotCount: 34, glow: nil)
    case "TitaniumAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(0.03, 0.03, 0.04), ayuBadgeColor(0.20, 0.20, 0.22), ayuBadgeColor(0.07, 0.07, 0.08)], foreground: ayuBadgeColor(0.62, 0.62, 0.64), secondary: ayuBadgeColor(0.42, 0.42, 0.45), text: ayuBadgeColor(0.86, 0.86, 0.88), watermark: 0, dots: [], dotRadius: 0 ... 0, dotCount: 0, glow: ayuBadgeColor(1, 1, 1, 0.08))
    case "ProAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(0.44, 0.24, 0.98), ayuBadgeColor(0.70, 0.30, 0.62), ayuBadgeColor(0.96, 0.42, 0.20)], foreground: .white, secondary: ayuBadgeColor(1, 0.86, 0.76), text: .white, watermark: 0.12, dots: [], dotRadius: 0 ... 0, dotCount: 0, glow: nil)
    case "DayAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(1, 0.91, 0.95), ayuBadgeColor(0.89, 0.88, 1)], foreground: ayuBadgeColor(0.60, 0.40, 0.98), secondary: ayuBadgeColor(1, 0.45, 0.62), text: ayuBadgeColor(0.45, 0.30, 0.92), watermark: 0, dots: [], dotRadius: 0 ... 0, dotCount: 0, glow: ayuBadgeColor(1, 1, 1, 0.5))
    case "DuckyAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(0.02, 0.02, 0.02), ayuBadgeColor(0.08, 0.05, 0.03)], foreground: ayuBadgeColor(1, 0.85, 0.22), secondary: ayuBadgeColor(1, 0.60, 0.10), text: .white, watermark: 0, dots: [ayuBadgeColor(0.62, 0.32, 0.10, 0.85), ayuBadgeColor(0.45, 0.22, 0.08, 0.85)], dotRadius: 0.5 ... 1.1, dotCount: 26, glow: nil)
    case "SparklingAppBadge":
        return AyuBadgeStyle(colors: [ayuBadgeColor(0.08, 0.08, 0.40), ayuBadgeColor(0.20, 0.18, 0.72), ayuBadgeColor(0.08, 0.08, 0.40)], foreground: ayuBadgeColor(0.56, 0.58, 1), secondary: ayuBadgeColor(0.82, 0.82, 1), text: .white, watermark: 0, dots: [ayuBadgeColor(1, 1, 1, 0.85), ayuBadgeColor(0.75, 0.80, 1, 0.8)], dotRadius: 0.3 ... 0.8, dotCount: 30, glow: ayuBadgeColor(0.55, 0.55, 1, 0.35))
    default:
        // The default badge wears the colors of the chosen app icon.
        let name = AyuGramIconSettings.selectedName ?? UIApplication.shared.alternateIconName ?? ""
        let (top, bottom, mark) = ayuBadgeIconColors[name] ?? ("7B3FF2", "FF5C7A", "FFFFFF")
        let foreground = ayuHexColor(mark)
        return AyuBadgeStyle(colors: [ayuHexColor(top), ayuHexColor(bottom)], foreground: foreground, secondary: ayuHexColor(top), text: foreground, watermark: 0.0, dots: [], dotRadius: 0 ... 0, dotCount: 0, glow: nil)
    }
}

public let ayuGramAppBadgeStyles: [(name: String, title: String)] = [
    ("Components/AppBadge", "Default"),
    ("SkyAppBadge", "Sky"),
    ("NightAppBadge", "Night"),
    ("TitaniumAppBadge", "Titanium"),
    ("ProAppBadge", "Pro"),
    ("DayAppBadge", "Day"),
    ("DuckyAppBadge", "Ducky"),
    ("SparklingAppBadge", "Sparkling")
]

public let swiftgramAppBadgePrefix = "SG:"

public var ayuGramBundleImageLoader: ((String) -> UIImage?)?

public let swiftgramAppBadgeStyles: [(name: String, title: String)] = [
    ("SG:Components/AppBadge", "Default"),
    ("SG:SkyAppBadge", "Sky"),
    ("SG:NightAppBadge", "Night"),
    ("SG:TitaniumAppBadge", "Titanium"),
    ("SG:ProAppBadge", "Pro"),
    ("SG:DayAppBadge", "Day"),
    ("SG:DuckyAppBadge", "Ducky"),
    ("SG:SparklingAppBadge", "Sparkling")
]

public func ayuGramAppBadgeImage(style: String, scale: CGFloat) -> UIImage {
    if style.hasPrefix(swiftgramAppBadgePrefix), let image = ayuGramBundleImageLoader?(String(style.dropFirst(swiftgramAppBadgePrefix.count))) {
        return image
    }
    let style = ayuBadgeStyle(style)
    let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: style.text]
    let text = "NEWGRAM" as NSString
    let textSize = text.size(withAttributes: attributes)
    let base = CGSize(width: max(108.0, 28.0 + ceil(textSize.width) + 9.0), height: 23)
    let format = UIGraphicsImageRendererFormat.preferred()
    if scale > 0 {
        format.scale = scale
    }
    return UIGraphicsImageRenderer(size: base, format: format).image { renderer in
        let context = renderer.cgContext
        let capsule = UIBezierPath(roundedRect: CGRect(origin: .zero, size: base), cornerRadius: base.height / 2)
        context.saveGState()
        capsule.addClip()
        let cgColors = style.colors.map { $0.cgColor } as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: cgColors, locations: nil) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: base.width, y: base.height), options: [])
        }
        if let glow = style.glow, let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [glow.cgColor, glow.withAlphaComponent(0).cgColor] as CFArray, locations: nil) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: base.height * 0.6), options: [])
        }
        var seed: UInt32 = 0x41595547
        func next() -> CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed >> 8) / CGFloat(1 << 24)
        }
        for index in 0 ..< style.dotCount {
            let radius = style.dotRadius.lowerBound + (style.dotRadius.upperBound - style.dotRadius.lowerBound) * next()
            let point = CGPoint(x: next() * base.width, y: next() * base.height)
            style.dots[index % style.dots.count].setFill()
            UIBezierPath(ovalIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)).fill()
        }
        if style.watermark > 0 {
            ayuPlane(CGRect(x: -3, y: -10, width: 116, height: 45), foreground: UIColor.black.withAlphaComponent(style.watermark), secondary: UIColor.black.withAlphaComponent(style.watermark * 0.65))
        }
        context.restoreGState()
        ayuPlane(CGRect(x: 9, y: 4, width: 14, height: 15), foreground: style.foreground, secondary: style.secondary)
        text.draw(at: CGPoint(x: 28, y: (base.height - textSize.height) / 2), withAttributes: attributes)
    }
}

func ayuGramAppBadgeImage() -> UIImage {
    let personal = AyuGramPersonalization.shared.settings
    if personal.appBadgeEnabled {
        if !personal.appBadgeStudio.isEmpty, let image = AyuGramAppBadgeHooks.studioImage(personal.appBadgeStudio) {
            return image
        }
        return ayuGramCustomAppBadgeImage(personal, scale: 0)
    }
    return ayuGramAppBadgeImage(style: UserDefaults.standard.string(forKey: "customAppBadge") ?? "", scale: 0)
}

public func ayuGramCustomAppBadgeImage(_ settings: AyuGramPersonalizationSettings, scale: CGFloat) -> UIImage {
    let text = String(settings.appBadgeText.prefix(18)) as NSString
    let textColor: UIColor = settings.appBadgeDarkText ? UIColor(white: 0.08, alpha: 1.0) : .white
    let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: textColor]
    let textSize = text.length == 0 ? CGSize() : text.size(withAttributes: attributes)
    var picture: UIImage?
    if settings.appBadgeShowsIcon, let url = AyuGramPersonalization.shared.appBadgeImageURL {
        picture = UIImage(contentsOfFile: url.path)
    }
    let hasIcon = settings.appBadgeShowsIcon
    let iconWidth: CGFloat = hasIcon ? 17.0 : 0.0
    var width: CGFloat = 8.0 + iconWidth + 8.0
    if text.length > 0 {
        width = (hasIcon ? 7.0 + iconWidth + 4.0 : 10.0) + ceil(textSize.width) + 10.0
    }
    let base = CGSize(width: max(31.0, width), height: 23)
    let format = UIGraphicsImageRendererFormat.preferred()
    if scale > 0 {
        format.scale = scale
    }
    return UIGraphicsImageRenderer(size: base, format: format).image { renderer in
        let context = renderer.cgContext
        let capsule = UIBezierPath(roundedRect: CGRect(origin: .zero, size: base), cornerRadius: base.height / 2)
        context.saveGState()
        capsule.addClip()
        let colors = [ayuHexColor(settings.appBadgeTop).cgColor, ayuHexColor(settings.appBadgeBottom).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: base.width, y: base.height), options: [])
        }
        context.restoreGState()
        if hasIcon {
            let iconRect = CGRect(x: text.length > 0 ? 7.0 : (base.width - 17.0) / 2.0, y: 3, width: 17, height: 17)
            if let picture {
                context.saveGState()
                UIBezierPath(ovalIn: iconRect).addClip()
                let side = min(picture.size.width, picture.size.height)
                let ratio = 17.0 / max(1.0, side)
                let drawSize = CGSize(width: picture.size.width * ratio, height: picture.size.height * ratio)
                picture.draw(in: CGRect(x: iconRect.midX - drawSize.width / 2.0, y: iconRect.midY - drawSize.height / 2.0, width: drawSize.width, height: drawSize.height))
                context.restoreGState()
            } else {
                ayuPlane(iconRect, foreground: textColor, secondary: textColor.withAlphaComponent(0.7))
            }
        }
        if text.length > 0 {
            text.draw(at: CGPoint(x: hasIcon ? 28.0 : 10.0, y: (base.height - textSize.height) / 2), withAttributes: attributes)
        }
    }
}

public func ayuGramSettingsIcon() -> UIImage {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 29, height: 29)).image { _ in
        ayuDrawAppIcon(CGRect(x: 0, y: 0, width: 29, height: 29), cornerRadius: 7)
    }
    return AyuGramAppBadgeHooks.recolor(image, "ayugram") ?? image
}

public func ayuGramLargeIcon(size: CGFloat) -> UIImage {
    return UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
        ayuDrawAppIcon(CGRect(x: 0, y: 0, width: size, height: size), cornerRadius: size * 0.24)
    }
}

public func ayuGramMemberBadgeImage() -> UIImage {
    return newgramMemberBadge
}

private func ayuHexColor(_ hex: String) -> UIColor {
    var value: UInt64 = 0
    Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))).scanHexInt64(&value)
    return UIColor(red: CGFloat((value >> 16) & 0xff) / 255.0, green: CGFloat((value >> 8) & 0xff) / 255.0, blue: CGFloat(value & 0xff) / 255.0, alpha: 1.0)
}

private var ayuCustomBadgeCache: [String: UIImage] = [:]
private let ayuCustomBadgeLock = NSLock()

public func ayuGramCustomBadgeImage(_ badge: AyuGramCustomBadge, size: CGFloat = 22.0) -> UIImage {
    let key = "\(badge.symbol)|\(badge.emoji)|\(badge.shape)|\(badge.top)|\(badge.bottom)|\(badge.darkGlyph)|\(size)"
    ayuCustomBadgeLock.lock()
    let cached = ayuCustomBadgeCache[key]
    ayuCustomBadgeLock.unlock()
    if let cached {
        return cached
    }
    let scale = size / 22.0
    let top = ayuHexColor(badge.top)
    let bottom = ayuHexColor(badge.bottom)
    let image = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { context in
        let rect = CGRect(x: 1.5 * scale, y: 1.5 * scale, width: 19.0 * scale, height: 19.0 * scale)
        var path: UIBezierPath?
        switch badge.shape {
        case 1:
            path = UIBezierPath(ovalIn: rect)
        case 2:
            let seal = UIBezierPath()
            for index in 0 ..< 32 {
                let angle = CGFloat(index) * .pi / 16.0 - .pi / 2.0
                let radius = (index % 2 == 0 ? 10.8 : 9.6) * scale
                let point = CGPoint(x: size / 2.0 + cos(angle) * radius, y: size / 2.0 + sin(angle) * radius)
                if index == 0 { seal.move(to: point) } else { seal.addLine(to: point) }
            }
            seal.close()
            path = seal
        case 3:
            path = nil
        default:
            path = UIBezierPath(roundedRect: rect, cornerRadius: 6.0 * scale)
        }
        if let path {
            context.cgContext.saveGState()
            path.addClip()
            let colors = [top.cgColor, bottom.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 1.0]) {
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0.0, y: 0.0), end: CGPoint(x: 0.0, y: size), options: [])
            }
            context.cgContext.restoreGState()
        }
        let glyphColor: UIColor = path == nil ? top : (badge.darkGlyph ? UIColor(white: 0.08, alpha: 1.0) : .white)
        let emoji = badge.emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        if !emoji.isEmpty {
            let font = UIFont.systemFont(ofSize: (path == nil ? 17.0 : 12.5) * scale)
            let text = NSAttributedString(string: String(emoji.prefix(2)), attributes: [.font: font])
            let bounds = text.boundingRect(with: CGSize(width: size * 2.0, height: size * 2.0), options: [.usesLineFragmentOrigin], context: nil)
            text.draw(at: CGPoint(x: (size - bounds.width) / 2.0, y: (size - bounds.height) / 2.0))
        } else if !badge.symbol.isEmpty {
            let pointSize = (path == nil ? 16.0 : 11.0) * scale
            if let symbol = UIImage(systemName: badge.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .bold))?.withTintColor(glyphColor, renderingMode: .alwaysOriginal) {
                let symbolSize = symbol.size
                symbol.draw(in: CGRect(x: (size - symbolSize.width) / 2.0, y: (size - symbolSize.height) / 2.0, width: symbolSize.width, height: symbolSize.height))
            }
        }
    }
    ayuCustomBadgeLock.lock()
    if ayuCustomBadgeCache.count > 400 {
        ayuCustomBadgeCache.removeAll()
    }
    ayuCustomBadgeCache[key] = image
    ayuCustomBadgeLock.unlock()
    return image
}

public func ayuGramBadgeImage(kind: String?, peerId: Int64) -> UIImage {
    switch kind {
    case "member":
        return ayuGramMemberBadgeImage()
    case "supporter":
        if let badge = AyuGramClientBadges.shared.supporterBadge(peerId: peerId) {
            return ayuGramCustomBadgeImage(badge)
        }
        return ayuGramMemberBadgeImage()
    case "updates", "peek":
        return ayuGramChannelBadgeImage()
    default:
        return ayuGramOwnerBadgeImage()
    }
}

private weak var ayuBadgeToastView: UIView?

public func ayuGramShowBadgeToast(markdown: String, from view: UIView) {
    guard let window = view.window else {
        return
    }
    ayuBadgeToastView?.removeFromSuperview()
    let text = NSMutableAttributedString()
    let regular = UIFont.systemFont(ofSize: 14.0)
    let bold = UIFont.systemFont(ofSize: 14.0, weight: .semibold)
    for (index, part) in markdown.components(separatedBy: "**").enumerated() where !part.isEmpty {
        text.append(NSAttributedString(string: part, attributes: [.font: index % 2 == 1 ? bold : regular, .foregroundColor: UIColor.white]))
    }
    let container = UIView()
    container.backgroundColor = UIColor(white: 0.12, alpha: 0.96)
    container.layer.cornerRadius = 14.0
    container.layer.cornerCurve = .continuous
    container.layer.shadowColor = UIColor.black.cgColor
    container.layer.shadowOpacity = 0.25
    container.layer.shadowRadius = 12.0
    container.layer.shadowOffset = CGSize(width: 0.0, height: 4.0)
    container.isUserInteractionEnabled = false
    let icon = UIImageView(image: ayuGramMemberBadgeImage())
    let label = UILabel()
    label.numberOfLines = 0
    label.attributedText = text
    container.addSubview(icon)
    container.addSubview(label)
    let width = min(window.bounds.width - 24.0, 420.0)
    let labelSize = label.sizeThatFits(CGSize(width: width - 56.0, height: 200.0))
    let height = max(48.0, ceil(labelSize.height) + 24.0)
    icon.frame = CGRect(x: 14.0, y: (height - 22.0) / 2.0, width: 22.0, height: 22.0)
    label.frame = CGRect(x: 46.0, y: (height - ceil(labelSize.height)) / 2.0, width: width - 56.0, height: ceil(labelSize.height))
    container.frame = CGRect(x: (window.bounds.width - width) / 2.0, y: window.bounds.height - window.safeAreaInsets.bottom - height - 70.0, width: width, height: height)
    window.addSubview(container)
    ayuBadgeToastView = container
    container.alpha = 0.0
    container.transform = CGAffineTransform(translationX: 0.0, y: 16.0)
    UIView.animate(withDuration: 0.35, delay: 0.0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.0, options: [], animations: {
        container.alpha = 1.0
        container.transform = .identity
    }, completion: { _ in
        UIView.animate(withDuration: 0.3, delay: 3.2, options: [], animations: {
            container.alpha = 0.0
        }, completion: { _ in
            container.removeFromSuperview()
        })
    })
}
