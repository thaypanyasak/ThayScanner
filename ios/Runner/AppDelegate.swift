import Flutter
import ImageIO
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)

    if let controller = window?.rootViewController as? FlutterViewController {
      let messenger = controller.binaryMessenger

      // 1. Offline Apple Vision OCR (Thai & English)
      let ocrChannel = FlutterMethodChannel(
        name: "smart_scan/vision_ocr",
        binaryMessenger: messenger
      )
      ocrChannel.setMethodCallHandler { call, result in
        if call.method == "recognizeText",
           let args = call.arguments as? [String: Any],
           let imagePath = args["imagePath"] as? String {
          Self.performVisionOcr(imagePath: imagePath, result: result)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }

      // 2. Metal GPU Core Image Filter & Parallel PDFKit/UIGraphicsPDFRenderer Engine
      let imgChannel = FlutterMethodChannel(
        name: "com.smartscan/native_image",
        binaryMessenger: messenger
      )
      imgChannel.setMethodCallHandler { call, result in
        guard let args = call.arguments as? [String: Any] else {
          result(FlutterMethodNotImplemented)
          return
        }

        switch call.method {
        case "processImage":
          let inputPath = args["inputPath"] as? String ?? ""
          let outputPath = args["outputPath"] as? String
          let filterType = args["filterType"] as? String ?? "original"
          let brightness = args["brightness"] as? Double ?? 0.0
          let contrast = args["contrast"] as? Double ?? 1.0
          let sharpness = args["sharpness"] as? Double ?? 0.25
          let rotationQuarterTurns = args["rotationQuarterTurns"] as? Int ?? 0
          let maxDimension = args["maxDimension"] as? Int ?? 0
          let jpegQuality = args["jpegQuality"] as? Double ?? 0.88

          DispatchQueue.global(qos: .userInitiated).async {
            if let data = NativeImageProcessor.shared.processImage(
              inputPath: inputPath,
              outputPath: outputPath,
              filterType: filterType,
              brightness: brightness,
              contrast: contrast,
              sharpness: sharpness,
              rotationQuarterTurns: rotationQuarterTurns,
              maxDimension: maxDimension,
              jpegQuality: jpegQuality
            ) {
              DispatchQueue.main.async {
                result(FlutterStandardTypedData(bytes: data))
              }
            } else {
              DispatchQueue.main.async {
                result(FlutterError(code: "PROCESS_FAILED", message: "ไม่สามารถประมวลผลรูปภาพได้", details: nil))
              }
            }
          }

        case "exportPdfNative":
          let pages = args["pages"] as? [[String: Any]] ?? []
          let outputPath = args["outputPath"] as? String ?? ""
          let paperSize = args["paperSize"] as? String ?? "a4"
          let maxDimension = args["maxDimension"] as? Int ?? 1800
          let jpegQuality = args["jpegQuality"] as? Double ?? 0.78
          let addMargin = args["addMargin"] as? Bool ?? true
          let showPageNumbers = args["showPageNumbers"] as? Bool ?? false
          let autoOrientation = args["autoOrientation"] as? Bool ?? true
          let watermarkText = args["watermarkText"] as? String
          let watermarkOpacity = args["watermarkOpacity"] as? Double ?? 0.22
          let watermarkFontSize = args["watermarkFontSize"] as? Double ?? 48.0

          DispatchQueue.global(qos: .userInitiated).async {
            if let exported = NativeImageProcessor.shared.exportPdf(
              pages: pages,
              outputPath: outputPath,
              paperSize: paperSize,
              maxDimension: maxDimension,
              jpegQuality: jpegQuality,
              addMargin: addMargin,
              showPageNumbers: showPageNumbers,
              autoOrientation: autoOrientation,
              watermarkText: watermarkText,
              watermarkOpacity: watermarkOpacity,
              watermarkFontSize: watermarkFontSize
            ) {
              DispatchQueue.main.async {
                result(["filePath": exported.path, "byteLength": exported.byteLength])
              }
            } else {
              DispatchQueue.main.async {
                result(FlutterError(code: "PDF_FAILED", message: "ไม่สามารถสร้างไฟล์ PDF ได้", details: nil))
              }
            }
          }

        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private static func performVisionOcr(imagePath: String, result: @escaping FlutterResult) {
    guard let image = UIImage(contentsOfFile: imagePath),
          let cgImage = image.cgImage else {
      result(FlutterError(code: "INVALID_IMAGE", message: "ไม่สามารถอ่านไฟล์รูปภาพสำหรับ OCR ได้", details: nil))
      return
    }

    DispatchQueue.global(qos: .userInitiated).async {
      let request = VNRecognizeTextRequest { req, error in
        if let error = error {
          DispatchQueue.main.async {
            result(FlutterError(code: "OCR_ERROR", message: error.localizedDescription, details: nil))
          }
          return
        }

        let observations = req.results as? [VNRecognizedTextObservation] ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        let fullText = lines.joined(separator: "\n")

        DispatchQueue.main.async {
          result(fullText)
        }
      }

      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      if #available(iOS 16.0, *) {
        request.recognitionLanguages = ["th-TH", "en-US"]
      } else {
        request.recognitionLanguages = ["en-US"]
      }

      let handler = VNImageRequestHandler(
        cgImage: cgImage,
        orientation: Self.cgOrientation(from: image.imageOrientation),
        options: [:]
      )
      do {
        try handler.perform([request])
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private static func cgOrientation(from uiOrientation: UIImage.Orientation) -> CGImagePropertyOrientation {
    switch uiOrientation {
    case .up: return .up
    case .down: return .down
    case .left: return .left
    case .right: return .right
    case .upMirrored: return .upMirrored
    case .downMirrored: return .downMirrored
    case .leftMirrored: return .leftMirrored
    case .rightMirrored: return .rightMirrored
    @unknown default: return .up
    }
  }
}
