import Foundation
import UIKit

private let ayuPlaneRays: [(points: String, delay: Double)] = [
    (points: "512.0,512.0 913.2,-933.3 1192.4,-824.8", delay: 0.00),
    (points: "512.0,512.0 1715.1,-383.8 1881.6,-99.6", delay: -1.68),
    (points: "512.0,512.0 2004.5,661.8 1945.0,955.3", delay: -3.36),
    (points: "512.0,512.0 1659.3,1478.3 1420.7,1705.4", delay: -0.84),
    (points: "512.0,512.0 1165.5,1862.2 970.7,1940.1", delay: -2.52),
    (points: "512.0,512.0 -168.4,-824.8 110.8,-933.3", delay: -0.42),
    (points: "512.0,512.0 -857.6,-99.6 -691.1,-383.8", delay: -2.10),
    (points: "512.0,512.0 -921.0,955.3 -980.5,661.8", delay: -3.78),
    (points: "512.0,512.0 -396.7,1705.4 -635.3,1478.3", delay: -1.26),
    (points: "512.0,512.0 53.3,1940.1 -141.5,1862.2", delay: -2.94)
]

private func ayuPlanePath(_ points: String) -> CGPath {
    let path = CGMutablePath()
    var first = true
    for pair in points.split(separator: " ") {
        let values = pair.split(separator: ",").compactMap { Double($0) }
        guard values.count == 2 else {
            continue
        }
        let point = CGPoint(x: values[0], y: values[1])
        if first {
            path.move(to: point)
            first = false
        } else {
            path.addLine(to: point)
        }
    }
    path.closeSubpath()
    return path
}

private func ayuPlaneColor(_ hex: UInt32, alpha: CGFloat = 1.0) -> UIColor {
    return UIColor(red: CGFloat((hex >> 16) & 0xff) / 255.0, green: CGFloat((hex >> 8) & 0xff) / 255.0, blue: CGFloat(hex & 0xff) / 255.0, alpha: alpha)
}

/// The Newgram icon that lives at the top of the settings: the mark floats over slowly turning rays.
final class AyuGramPlaneAnimationView: UIView {
    private let contentLayer = CALayer()
    private let iconLayer = CAGradientLayer()
    private let fanLayer = CALayer()
    private var rayLayers: [CAShapeLayer] = []
    private let markLayer = CALayer()
    private let diagonalLayer = CAGradientLayer()
    private let leftBar = CALayer()
    private let rightBar = CALayer()
    private var isAnimating = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.backgroundColor = .clear

        let full = CGRect(x: 0.0, y: 0.0, width: 1024.0, height: 1024.0)
        self.contentLayer.bounds = full
        self.layer.addSublayer(self.contentLayer)

        self.iconLayer.frame = full
        self.iconLayer.colors = [ayuPlaneColor(0x7b3ff2).cgColor, ayuPlaneColor(0xff5c7a).cgColor]
        self.iconLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.iconLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        self.iconLayer.cornerRadius = 230.0
        self.iconLayer.masksToBounds = true
        if #available(iOS 13.0, *) {
            self.iconLayer.cornerCurve = .continuous
        }
        self.contentLayer.addSublayer(self.iconLayer)

        self.fanLayer.frame = full
        self.iconLayer.addSublayer(self.fanLayer)
        for ray in ayuPlaneRays {
            let layer = CAShapeLayer()
            layer.frame = full
            layer.path = ayuPlanePath(ray.points)
            layer.fillColor = UIColor.white.cgColor
            layer.opacity = 0.06
            self.fanLayer.addSublayer(layer)
            self.rayLayers.append(layer)
        }

        // The mark on its 512-point canvas, drawn twice as large.
        self.markLayer.frame = full
        self.markLayer.shadowColor = UIColor.black.cgColor
        self.markLayer.shadowOpacity = 0.25
        self.markLayer.shadowOffset = CGSize(width: 0.0, height: 14.0)
        self.markLayer.shadowRadius = 18.0
        self.iconLayer.addSublayer(self.markLayer)

        self.diagonalLayer.frame = CGRect(x: 269.8, y: 288.0, width: 484.4, height: 448.0)
        self.diagonalLayer.colors = [ayuPlaneColor(0xffffff).cgColor, ayuPlaneColor(0xe6d6ff).cgColor, ayuPlaneColor(0xffffff).cgColor]
        self.diagonalLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        self.diagonalLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        let diagonalPath = CGMutablePath()
        diagonalPath.move(to: CGPoint(x: 84.4, y: 0.0))
        diagonalPath.addLine(to: CGPoint(x: 484.4, y: 352.0))
        diagonalPath.addLine(to: CGPoint(x: 400.0, y: 448.0))
        diagonalPath.addLine(to: CGPoint(x: 0.0, y: 96.0))
        diagonalPath.closeSubpath()
        let diagonalMask = CAShapeLayer()
        diagonalMask.path = diagonalPath
        self.diagonalLayer.mask = diagonalMask
        self.markLayer.addSublayer(self.diagonalLayer)

        self.leftBar.frame = CGRect(x: 248.0, y: 272.0, width: 128.0, height: 536.0)
        self.rightBar.frame = CGRect(x: 648.0, y: 216.0, width: 128.0, height: 536.0)
        for bar in [self.leftBar, self.rightBar] {
            bar.cornerRadius = 64.0
            bar.backgroundColor = UIColor.white.cgColor
            self.markLayer.addSublayer(bar)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(self.bounds.width, self.bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.contentLayer.position = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        self.contentLayer.transform = CATransform3DMakeScale(side / 1024.0, side / 1024.0, 1.0)
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if self.window != nil {
            self.startAnimating()
        } else {
            self.stopAnimating()
        }
    }

    private func breathing(_ keyPath: String, from: Double, to: Double, half: Double, offset: Double = 0.0) -> CAAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = half
        animation.autoreverses = true
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.timeOffset = offset
        return animation
    }

    func startAnimating() {
        if self.isAnimating {
            return
        }
        self.isAnimating = true
        if UIAccessibility.isReduceMotionEnabled {
            return
        }
        let degree = Double.pi / 180.0
        self.fanLayer.add(self.breathing("transform.rotation.z", from: -6.0 * degree, to: 6.0 * degree, half: 4.5), forKey: "sway")
        for (index, layer) in self.rayLayers.enumerated() {
            layer.add(self.breathing("opacity", from: 0.03, to: 0.16, half: 2.1, offset: -ayuPlaneRays[index].delay), forKey: "pulse")
        }
        self.markLayer.add(self.breathing("transform.translation.y", from: 10.0, to: -14.0, half: 1.6), forKey: "float")
        self.markLayer.add(self.breathing("transform.rotation.z", from: -1.5 * degree, to: 1.5 * degree, half: 1.6), forKey: "tilt")
    }

    func stopAnimating() {
        if !self.isAnimating {
            return
        }
        self.isAnimating = false
        self.fanLayer.removeAllAnimations()
        self.markLayer.removeAllAnimations()
        for layer in self.rayLayers {
            layer.removeAllAnimations()
        }
    }
}
