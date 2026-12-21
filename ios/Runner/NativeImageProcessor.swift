import CoreImage
import CoreGraphics
import Foundation
import ImageIO
import Metal
import MobileCoreServices
import UIKit

/// Hardware-accelerated Core Image (Metal GPU) image filter & parallel PDF engine.
/// Zero external pods required — uses only built-in Apple frameworks.
@available(iOS 13.0, *)
final class NativeImageProcessor {
  static let shared = NativeImageProcessor()

  private let ciContext: CIContext
  private let processingQueue = DispatchQueue(
    label: "com.smartscan.native_image.queue",
    qos: .userInitiated,
    attributes: .concurrent
  )

  private init() {
    if let device = MTLCreateSystemDefaultDevice() {
      ciContext = CIContext(
        mtlDevice: device,
        options: [
          .cacheIntermediates: false,
          .useSoftwareRenderer: false,
        ]
      )
    } else {
      ciContext = CIContext(options: [.cacheIntermediates: false])
    }
  }

  /// Processes a single image file with EXIF normalization, rotation,
  /// illumination normalization, 5 CamScanner-style presets, and hardware JPEG encode.
  func processImage(
    inputPath: String,
    outputPath: String?,
    filterType: String,
    brightness: Double,
    contrast: Double,
    sharpness: Double,
    rotationQuarterTurns: Int,
    maxDimension: Int,
    jpegQuality: Double
  ) -> Data? {
    guard let url = URL(fileURLWithPath: inputPath) as URL?,
          var ciImage = loadOrientedCIImage(from: url) else {
      return nil
    }

    // 1. Cap longest edge early to keep GPU memory low & frame times ~15-40ms.
    if maxDimension > 0 {
      let extent = ciImage.extent
      let longest = max(extent.width, extent.height)
      if longest > CGFloat(maxDimension) {
        let scale = CGFloat(maxDimension) / longest
        ciImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
      }
    }

    // 2. Apply clockwise 90° quarter turns.
    let turns = ((rotationQuarterTurns % 4) + 4) % 4
    if turns != 0 {
      let radians = -CGFloat(turns) * (.pi / 2.0)
      ciImage = ciImage.transformed(by: CGAffineTransform(rotationAngle: radians))
    }
    ciImage = normalizeOrigin(ciImage)

    // 3. Apply chosen filter preset with Background Illumination Normalization.
    switch filterType {
    case "magicColor":
      ciImage = applyMagicColor(ciImage)
    case "lighten":
      ciImage = applyLighten(ciImage)
    case "grayscale":
      ciImage = applyGrayscale(ciImage)
    case "blackWhite":
      ciImage = applyBlackWhite(ciImage)
    default:
      break
    }

    // 4. Fine-tune brightness, contrast, and sharpness if altered.
    if abs(brightness) > 0.005 || abs(contrast - 1.0) > 0.005 {
      if let controls = CIFilter(name: "CIColorControls") {
        controls.setValue(ciImage, forKey: kCIInputImageKey)
        controls.setValue(brightness * 0.55, forKey: kCIInputBrightnessKey)
        controls.setValue(contrast, forKey: kCIInputContrastKey)
        if let out = controls.outputImage {
          ciImage = out
        }
      }
    }

    if sharpness > 0.01 {
      if let sharp = CIFilter(name: "CISharpenLuminance") {
        sharp.setValue(ciImage, forKey: kCIInputImageKey)
        sharp.setValue(min(1.5, sharpness), forKey: kCIInputSharpnessKey)
        if let out = sharp.outputImage {
          ciImage = out
        }
      }
    }

    ciImage = normalizeOrigin(ciImage)

    guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
      return nil
    }

    guard let jpegData = encodeJPEG(cgImage: cgImage, quality: jpegQuality) else {
      return nil
    }

    if let outPath = outputPath, !outPath.isEmpty {
      let outURL = URL(fileURLWithPath: outPath)
      try? FileManager.default.createDirectory(
        at: outURL.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try? jpegData.write(to: outURL, options: .atomic)
    }

    return jpegData
  }

  /// Exports a multi-page PDF using `UIGraphicsPDFRenderer` with Core Text
  /// rendering for crisp Thai tone marks on watermarks and page numbers.
  func exportPdf(
    pages: [[String: Any]],
    outputPath: String,
    paperSize: String,
    maxDimension: Int,
    jpegQuality: Double,
    addMargin: Bool,
    showPageNumbers: Bool,
    autoOrientation: Bool,
    watermarkText: String?,
    watermarkOpacity: Double,
    watermarkFontSize: Double
  ) -> (path: String, byteLength: Int)? {
    guard !pages.isEmpty else { return nil }

    let total = pages.count
    var renderedData = Array<Data?>(repeating: nil, count: total)
    let semaphore = DispatchSemaphore(value: 2) // parallel 2-3 pages max for RAM safety
    let group = DispatchGroup()
    let lock = NSLock()

    for i in 0 ..< total {
      let item = pages[i]
      semaphore.wait()
      group.enter()

      processingQueue.async { [weak self] in
        defer {
          semaphore.signal()
          group.leave()
        }
        autoreleasepool {
          guard let self = self else { return }
          let cachedPath = item["cachedProcessedPath"] as? String
          let originalPath = item["originalPath"] as? String ?? ""
          let filterType = item["filterType"] as? String ?? "original"
          let brightness = item["brightness"] as? Double ?? 0.0
          let contrast = item["contrast"] as? Double ?? 1.0
          let sharpness = item["sharpness"] as? Double ?? 0.25
          let turns = item["rotationQuarterTurns"] as? Int ?? 0

          let data: Data?
          if let cached = cachedPath,
             !cached.isEmpty,
             FileManager.default.fileExists(atPath: cached),
             let existing = try? Data(contentsOf: URL(fileURLWithPath: cached)) {
            data = existing
          } else {
            data = self.processImage(
              inputPath: originalPath,
              outputPath: nil,
              filterType: filterType,
              brightness: brightness,
              contrast: contrast,
              sharpness: sharpness,
              rotationQuarterTurns: turns,
              maxDimension: maxDimension,
              jpegQuality: jpegQuality
            )
          }

          lock.lock()
          renderedData[i] = data
          lock.unlock()
        }
      }
    }

    group.wait()

    let outURL = URL(fileURLWithPath: outputPath)
    try? FileManager.default.createDirectory(
      at: outURL.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    let format = UIGraphicsPDFRendererFormat()
    let renderer = UIGraphicsPDFRenderer(
      bounds: CGRect(x: 0, y: 0, width: 595.2, height: 841.8),
      format: format
    )

    let pdfData = renderer.pdfData { context in
      for i in 0 ..< total {
        autoreleasepool {
          guard let imgData = renderedData[i],
                let uiImg = UIImage(data: imgData) else { return }

          let imgSize = uiImg.size
          let isLandscape = imgSize.width > imgSize.height
          let pageBounds = self.resolvePageBounds(
            paperSize: paperSize,
            imgSize: imgSize,
            autoOrientation: autoOrientation,
            isLandscape: isLandscape
          )

          context.beginPage(withBounds: pageBounds, pageInfo: [:])

          let margin: CGFloat = addMargin ? 20.0 : 0.0
          let bottomExtra: CGFloat = showPageNumbers ? 18.0 : 0.0
          let contentRect = CGRect(
            x: margin,
            y: margin,
            width: max(1, pageBounds.width - margin * 2),
            height: max(1, pageBounds.height - margin * 2 - bottomExtra)
          )

          let drawRect = self.aspectFitRect(imageSize: imgSize, in: contentRect)
          uiImg.draw(in: drawRect)

          // Crisp diagonal Thai watermark via NSAttributedString / Core Text.
          if let wm = watermarkText?.trimmingCharacters(in: .whitespacesAndNewlines),
             !wm.isEmpty {
            let cgCtx = context.cgContext
            cgCtx.saveGState()
            cgCtx.translateBy(x: pageBounds.midX, y: pageBounds.midY)
            cgCtx.rotate(by: -0.52)

            let wmColor = UIColor(white: 0.35, alpha: CGFloat(max(0.06, min(0.75, watermarkOpacity))))
            let wmFont = UIFont.systemFont(ofSize: CGFloat(max(18, min(92, watermarkFontSize))), weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
              .font: wmFont,
              .foregroundColor: wmColor,
            ]
            let attrStr = NSAttributedString(string: wm, attributes: attrs)
            let strSize = attrStr.size()
            attrStr.draw(at: CGPoint(x: -strSize.width / 2, y: -strSize.height / 2))
            cgCtx.restoreGState()
          }

          // Page number footer via NSAttributedString (Thai-safe Core Text).
          if showPageNumbers {
            let footerStr = "\(i + 1) / \(total)"
            let footerAttrs: [NSAttributedString.Key: Any] = [
              .font: UIFont.systemFont(ofSize: 9.5, weight: .medium),
              .foregroundColor: UIColor.darkGray,
            ]
            let attrFooter = NSAttributedString(string: footerStr, attributes: footerAttrs)
            let fSize = attrFooter.size()
            attrFooter.draw(
              at: CGPoint(
                x: (pageBounds.width - fSize.width) / 2,
                y: pageBounds.height - margin - fSize.height - 2
              )
            )
          }
        }
      }
    }

    do {
      try pdfData.write(to: outURL, options: .atomic)
      return (outputPath, pdfData.count)
    } catch {
      return nil
    }
  }

  // MARK: - Core Image CamScanner-style Filter Pipelines

  /// Illumination normalization: removes hand shadows & warm indoor lighting
  /// while preserving crisp ink strokes and stamp colors.
  private func normalizeIllumination(_ input: CIImage, blurRadius: CGFloat) -> CIImage {
    let extent = input.extent
    let downScale: CGFloat = 0.25
    let small = input
      .clampedToExtent()
      .transformed(by: CGAffineTransform(scaleX: downScale, y: downScale))

    guard let blur = CIFilter(name: "CIGaussianBlur") else { return input }
    blur.setValue(small, forKey: kCIInputImageKey)
    blur.setValue(blurRadius * downScale, forKey: kCIInputRadiusKey)

    guard let blurredSmall = blur.outputImage else { return input }
    let bg = blurredSmall
      .transformed(by: CGAffineTransform(scaleX: 1.0 / downScale, y: 1.0 / downScale))
      .cropped(to: extent)

    // Slightly lift background floor to avoid dividing by near-zero noise.
    guard let floorLift = CIFilter(name: "CIColorMatrix") else { return input }
    floorLift.setValue(bg, forKey: kCIInputImageKey)
    floorLift.setValue(CIVector(x: 0.92, y: 0, z: 0, w: 0), forKey: "inputRVector")
    floorLift.setValue(CIVector(x: 0, y: 0.92, z: 0, w: 0), forKey: "inputGVector")
    floorLift.setValue(CIVector(x: 0, y: 0, z: 0.92, w: 0), forKey: "inputBVector")
    floorLift.setValue(CIVector(x: 0.08, y: 0.08, z: 0.08, w: 0), forKey: "inputBiasVector")

    guard let safeBg = floorLift.outputImage?.cropped(to: extent),
          let divide = CIFilter(name: "CIDivideBlendMode") else {
      return input
    }
    divide.setValue(input, forKey: kCIInputImageKey)
    divide.setValue(safeBg, forKey: kCIInputBackgroundImageKey)
    return divide.outputImage?.cropped(to: extent) ?? input
  }

  private func applyMagicColor(_ input: CIImage) -> CIImage {
    var img = normalizeIllumination(input, blurRadius: 56)
    if let controls = CIFilter(name: "CIColorControls") {
      controls.setValue(img, forKey: kCIInputImageKey)
      controls.setValue(1.30, forKey: kCIInputContrastKey)
      controls.setValue(1.26, forKey: kCIInputSaturationKey)
      controls.setValue(0.04, forKey: kCIInputBrightnessKey)
      if let out = controls.outputImage { img = out }
    }
    if let sharp = CIFilter(name: "CIUnsharpMask") {
      sharp.setValue(img, forKey: kCIInputImageKey)
      sharp.setValue(1.8, forKey: kCIInputRadiusKey)
      sharp.setValue(0.55, forKey: kCIInputIntensityKey)
      if let out = sharp.outputImage { img = out }
    }
    return img.cropped(to: input.extent)
  }

  private func applyLighten(_ input: CIImage) -> CIImage {
    var img = normalizeIllumination(input, blurRadius: 48)
    if let shadowLift = CIFilter(name: "CIHighlightShadowAdjust") {
      shadowLift.setValue(img, forKey: kCIInputImageKey)
      shadowLift.setValue(0.35, forKey: "inputShadowAmount")
      shadowLift.setValue(0.95, forKey: "inputHighlightAmount")
      if let out = shadowLift.outputImage { img = out }
    }
    if let controls = CIFilter(name: "CIColorControls") {
      controls.setValue(img, forKey: kCIInputImageKey)
      controls.setValue(1.08, forKey: kCIInputContrastKey)
      controls.setValue(0.06, forKey: kCIInputBrightnessKey)
      if let out = controls.outputImage { img = out }
    }
    return img.cropped(to: input.extent)
  }

  private func applyGrayscale(_ input: CIImage) -> CIImage {
    var img = normalizeIllumination(input, blurRadius: 52)
    if let mono = CIFilter(name: "CIPhotoEffectMono") {
      mono.setValue(img, forKey: kCIInputImageKey)
      if let out = mono.outputImage { img = out }
    }
    if let controls = CIFilter(name: "CIColorControls") {
      controls.setValue(img, forKey: kCIInputImageKey)
      controls.setValue(1.38, forKey: kCIInputContrastKey)
      controls.setValue(0.05, forKey: kCIInputBrightnessKey)
      if let out = controls.outputImage { img = out }
    }
    if let sharp = CIFilter(name: "CISharpenLuminance") {
      sharp.setValue(img, forKey: kCIInputImageKey)
      sharp.setValue(0.45, forKey: kCIInputSharpnessKey)
      if let out = sharp.outputImage { img = out }
    }
    return img.cropped(to: input.extent)
  }

  private func applyBlackWhite(_ input: CIImage) -> CIImage {
    var img = normalizeIllumination(input, blurRadius: 42)
    if let mono = CIFilter(name: "CIPhotoEffectMono") {
      mono.setValue(img, forKey: kCIInputImageKey)
      if let out = mono.outputImage { img = out }
    }
    // Crisp S-curve: pure white background, rich black text strokes without speckle noise.
    if let curve = CIFilter(name: "CIToneCurve") {
      curve.setValue(img, forKey: kCIInputImageKey)
      curve.setValue(CIVector(x: 0.0, y: 0.0), forKey: "inputPoint0")
      curve.setValue(CIVector(x: 0.32, y: 0.03), forKey: "inputPoint1")
      curve.setValue(CIVector(x: 0.62, y: 0.55), forKey: "inputPoint2")
      curve.setValue(CIVector(x: 0.78, y: 0.98), forKey: "inputPoint3")
      curve.setValue(CIVector(x: 1.0, y: 1.0), forKey: "inputPoint4")
      if let out = curve.outputImage { img = out }
    }
    return img.cropped(to: input.extent)
  }

  // MARK: - Helpers

  private func loadOrientedCIImage(from url: URL) -> CIImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let cgImg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
      return nil
    }
    let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
    let orientation = (props?[kCGImagePropertyOrientation] as? Int32) ?? 1
    return CIImage(cgImage: cgImg).oriented(forExifOrientation: orientation)
  }

  private func normalizeOrigin(_ img: CIImage) -> CIImage {
    let origin = img.extent.origin
    if origin.x == 0 && origin.y == 0 { return img }
    return img.transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
  }

  private func encodeJPEG(cgImage: CGImage, quality: Double) -> Data? {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(
      data,
      kUTTypeJPEG,
      1,
      nil
    ) else { return nil }
    let opts: [CFString: Any] = [
      kCGImageDestinationLossyCompressionQuality: max(0.2, min(1.0, quality)),
    ]
    CGImageDestinationAddImage(dest, cgImage, opts as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return data as Data
  }

  private func resolvePageBounds(
    paperSize: String,
    imgSize: CGSize,
    autoOrientation: Bool,
    isLandscape: Bool
  ) -> CGRect {
    switch paperSize {
    case "letter":
      return (autoOrientation && isLandscape)
        ? CGRect(x: 0, y: 0, width: 792, height: 612)
        : CGRect(x: 0, y: 0, width: 612, height: 792)
    case "auto":
      let targetLong: CGFloat = 842
      if imgSize.width >= imgSize.height {
        let h = targetLong * (imgSize.height / max(1, imgSize.width))
        return CGRect(x: 0, y: 0, width: targetLong, height: h)
      } else {
        let w = targetLong * (imgSize.width / max(1, imgSize.height))
        return CGRect(x: 0, y: 0, width: w, height: targetLong)
      }
    default: // a4
      return (autoOrientation && isLandscape)
        ? CGRect(x: 0, y: 0, width: 841.8, height: 595.2)
        : CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    }
  }

  private func aspectFitRect(imageSize: CGSize, in bounds: CGRect) -> CGRect {
    guard imageSize.width > 0, imageSize.height > 0 else { return bounds }
    let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
    let w = imageSize.width * scale
    let h = imageSize.height * scale
    return CGRect(
      x: bounds.midX - w / 2,
      y: bounds.midY - h / 2,
      width: w,
      height: h
    )
  }
}
