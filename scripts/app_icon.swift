// El icono de la app: el contorno de un pan de molde, crema sobre el marrón de la maqueta.
// PNG de 1024 × 1024 sin transparencia (iOS no la admite en el icono; las esquinas las pone iOS).
// Solo CoreGraphics e ImageIO, que trae macOS: sin nada que instalar.
//
//     swift scripts/app_icon.swift [salida]   (por defecto, App/Assets.xcassets/AppIcon.appiconset/AppIcon.png)
//
// El dibujo está en una cuadrícula de 120 × 120, la del diseño elegido, y se escala a 1024.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let grid: CGFloat = 120
let brown = CGColor(srgbRed: 0x9A / 255, green: 0x5B / 255, blue: 0x2E / 255, alpha: 1)
let cream = CGColor(srgbRed: 0xF6 / 255, green: 0xE7 / 255, blue: 0xD0 / 255, alpha: 1)
let strokeWidth: CGFloat = 6  // en la cuadrícula de 120

/// El pan de molde: la caja de abajo y la copa abombada que sobresale por los lados.
func loaf() -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 30, y: 92))
    path.addLine(to: CGPoint(x: 30, y: 56))
    path.addCurve(to: CGPoint(x: 30, y: 34), control1: CGPoint(x: 20, y: 54), control2: CGPoint(x: 18, y: 40))
    path.addCurve(to: CGPoint(x: 90, y: 34), control1: CGPoint(x: 42, y: 27), control2: CGPoint(x: 78, y: 27))
    path.addCurve(to: CGPoint(x: 90, y: 56), control1: CGPoint(x: 102, y: 40), control2: CGPoint(x: 100, y: 54))
    path.addLine(to: CGPoint(x: 90, y: 92))
    path.closeSubpath()
    return path
}

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"

guard let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else { fatalError("No se pudo crear el lienzo") }

context.setFillColor(brown)
context.fill(CGRect(x: 0, y: 0, width: size, height: size))

// La cuadrícula del diseño tiene el origen arriba; la de CoreGraphics, abajo.
let scale = CGFloat(size) / grid
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: scale, y: -scale)
context.addPath(loaf())
context.setStrokeColor(cream)
context.setLineWidth(strokeWidth)
context.setLineCap(.round)
context.setLineJoin(.round)
context.strokePath()

guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(
          URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("No se pudo preparar \(output)") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("No se pudo escribir \(output)") }
print("Icono escrito en \(output)")
