import CoreGraphics
import CoreML
import Foundation
#if os(iOS)
import Flutter
#else
import FlutterMacOS
#endif

final class PageOcrChannelGlitch {
  static let shared = PageOcrChannelGlitch()
  private let queue = DispatchQueue(label: "glitch.page_ocr", qos: .userInitiated)
  private var directory: String?
  private var detector: MLModel?
  private var prefill: MLModel?
  private var decode: MLModel?
  private var kCache: MLMultiArray?
  private var vCache: MLMultiArray?
  private var pageURL: String?
  private var page: CGImage?

  func attach(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "glitch/page_ocr", binaryMessenger: messenger)
    channel.setMethodCallHandler { [self] call, result in
      let args = call.arguments as? [String: Any] ?? [:]
      if call.method == "supported" {
        if #available(iOS 17, macOS 14, *) { result(true) } else { result(false) }
        return
      }
      queue.async {
        do {
          let value = try self.handle(call.method, args)
          DispatchQueue.main.async { result(value) }
        } catch {
          DispatchQueue.main.async { result(FlutterError(code: call.method, message: "\(error)", details: nil)) }
        }
      }
    }
  }

  static func half(_ bits: UInt16) -> Float {
    let sign: UInt32 = UInt32(bits & 0x8000) << 16
    let exponent = Int((bits >> 10) & 0x1F)
    let mantissa = UInt32(bits & 0x3FF)
    if exponent == 0 {
      return Float(bitPattern: sign) + Float(sign == 0 ? 1 : -1) * Float(mantissa) * Float(1.0 / 16777216.0)
    }
    if exponent == 31 { return mantissa == 0 ? (sign == 0 ? .infinity : -.infinity) : .nan }
    return Float(bitPattern: sign | UInt32(exponent + 112) << 23 | mantissa << 13)
  }

  struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
  }

  private func handle(_ method: String, _ args: [String: Any]) throws -> Any? {
    switch method {
    case "load":
      guard let dir = args["dir"] as? String else { throw Failure("args") }
      try load(dir)
      return nil
    case "detect":
      guard let source = args["source"] as? String, let width = args["width"] as? Int, let height = args["height"] as? Int else { throw Failure("args") }
      return try detect(source, width: width, height: height)
    case "crops":
      guard let source = args["source"] as? String, let rects = args["rects"] as? [[Double]], let sizes = args["sizes"] as? [[Int]] else { throw Failure("args") }
      return try crops(source, rects: rects, sizes: sizes)
    case "plain":
      guard let source = args["source"] as? String, let rects = args["rects"] as? [[Double]] else { throw Failure("args") }
      return try plain(source, rects: rects)
    case "prefill":
      return try prefill(args)
    case "decode":
      return try decodeStep(args)
    default:
      throw Failure("unsupported")
    }
  }

  private func load(_ dir: String) throws {
    if directory == dir, detector != nil { return }
    let configuration = MLModelConfiguration()
    configuration.computeUnits = .all
    func open(_ name: String) throws -> MLModel {
      try MLModel(contentsOf: URL(fileURLWithPath: "\(dir)/\(name).mlmodelc"), configuration: configuration)
    }
    detector = try open("det")
    prefill = try open("nova_prefill")
    decode = try open("nova_decode")
    directory = dir
  }

  private func image(_ source: String) throws -> CGImage {
    if pageURL == source, let page { return page }
    guard let input = CGImageSourceCreateWithURL(URL(fileURLWithPath: source) as CFURL, nil),
          let decoded = CGImageSourceCreateImageAtIndex(input, 0, [kCGImageSourceShouldCache: false] as CFDictionary) else { throw Failure("decode") }
    pageURL = source
    page = decoded
    return decoded
  }

  private func draw(_ image: CGImage, rect: CGRect?, width: Int, height: Int) throws -> CGContext {
    guard let bitmap = UpscaleBitmapGlitch.context(width: width, height: height) else { throw Failure("bitmap") }
    bitmap.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    bitmap.fill(CGRect(x: 0, y: 0, width: width, height: height))
    bitmap.interpolationQuality = .medium
    let part: CGImage
    if let rect {
      guard let cropped = image.cropping(to: rect) else { throw Failure("crop") }
      part = cropped
    } else {
      part = image
    }
    bitmap.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
    return bitmap
  }

  private func detect(_ source: String, width: Int, height: Int) throws -> [String: Any] {
    guard let detector else { throw Failure("not_loaded") }
    let image = try image(source)
    let scale = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
    let rw = max(32, Int(Double(image.width) * scale) / 32 * 32)
    let rh = max(32, Int(Double(image.height) * scale) / 32 * 32)
    let bitmap = try draw(image, rect: nil, width: rw, height: rh)
    guard let rgba = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { throw Failure("bitmap") }
    let array = try MLMultiArray(shape: [1, 3, height, width] as [NSNumber], dataType: .float32)
    let data = array.dataPointer.assumingMemoryBound(to: Float.self)
    let plane = width * height
    for i in 0..<(3 * plane) { data[i] = 1 }
    for y in 0..<rh {
      for x in 0..<rw {
        let p = (y * rw + x) * 4
        for c in 0..<3 { data[c * plane + y * width + x] = (Float(rgba[p + c]) / 255 - 0.5) / 0.5 }
      }
    }
    let output = try detector.prediction(from: MLDictionaryFeatureProvider(dictionary: ["x": MLFeatureValue(multiArray: array)]))
    guard let prob = output.featureValue(for: "prob")?.multiArrayValue else { throw Failure("output") }
    var values = [Float](repeating: 0, count: rw * rh)
    let strides = prob.strides.map { $0.intValue }
    let shape = prob.shape.map { $0.intValue }
    guard shape.count == 4 else { throw Failure("shape") }
    switch prob.dataType {
    case .float32:
      let source = prob.dataPointer.assumingMemoryBound(to: Float.self)
      for y in 0..<rh { for x in 0..<rw { values[y * rw + x] = source[y * strides[2] + x * strides[3]] } }
    default:
      let source = prob.dataPointer.assumingMemoryBound(to: UInt16.self)
      for y in 0..<rh { for x in 0..<rw { values[y * rw + x] = Self.half(source[y * strides[2] + x * strides[3]]) } }
    }
    return ["width": image.width, "height": image.height, "rw": rw, "rh": rh,
            "prob": FlutterStandardTypedData(float32: values.withUnsafeBufferPointer { Data(buffer: $0) })]
  }

  private func crops(_ source: String, rects: [[Double]], sizes: [[Int]]) throws -> [FlutterStandardTypedData] {
    let image = try image(source)
    var out: [FlutterStandardTypedData] = []
    for (rect, size) in zip(rects, sizes) {
      let bitmap = try draw(image, rect: CGRect(x: rect[0], y: rect[1], width: rect[2] - rect[0], height: rect[3] - rect[1]), width: size[0], height: size[1])
      guard let rgba = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { throw Failure("bitmap") }
      var rgb = [UInt8](repeating: 0, count: size[0] * size[1] * 3)
      for i in 0..<(size[0] * size[1]) { rgb[i * 3] = rgba[i * 4]; rgb[i * 3 + 1] = rgba[i * 4 + 1]; rgb[i * 3 + 2] = rgba[i * 4 + 2] }
      out.append(FlutterStandardTypedData(bytes: Data(rgb)))
    }
    return out
  }

  private func plain(_ source: String, rects: [[Double]]) throws -> [Bool] {
    let image = try image(source)
    return try rects.map { rect in
      let w = max(1, Int(rect[2] - rect[0])), h = max(1, Int(rect[3] - rect[1]))
      let bitmap = try draw(image, rect: CGRect(x: rect[0], y: rect[1], width: Double(w), height: Double(h)), width: w, height: h)
      guard let rgba = bitmap.data?.assumingMemoryBound(to: UInt8.self) else { throw Failure("bitmap") }
      var bright = 0
      for i in 0..<(w * h) {
        let luma = (Int(rgba[i * 4]) * 299 + Int(rgba[i * 4 + 1]) * 587 + Int(rgba[i * 4 + 2]) * 114) / 1000
        if luma >= 240 { bright += 1 }
      }
      return bright * 4 >= w * h * 3
    }
  }

  private func array(_ args: [String: Any], _ name: String, _ shape: [Int], int: Bool = false) throws -> MLMultiArray {
    guard let data = args[name] as? FlutterStandardTypedData else { throw Failure("args \(name)") }
    let array = try MLMultiArray(shape: shape as [NSNumber], dataType: int ? .int32 : .float32)
    guard data.data.count == array.count * 4 else { throw Failure("size \(name)") }
    data.data.withUnsafeBytes { bytes in
      _ = memcpy(array.dataPointer, bytes.baseAddress!, data.data.count)
    }
    return array
  }

  private func scalar(_ value: Int, shape: [Int]) throws -> MLMultiArray {
    let array = try MLMultiArray(shape: shape as [NSNumber], dataType: .int32)
    array.dataPointer.assumingMemoryBound(to: Int32.self)[0] = Int32(value)
    return array
  }

  private func argmax(_ output: MLFeatureProvider) throws -> Int {
    guard let logits = output.featureValue(for: "logits")?.multiArrayValue else { throw Failure("logits") }
    let count = logits.count
    var best = 0
    var bestValue = -Float.infinity
    switch logits.dataType {
    case .float32:
      let p = logits.dataPointer.assumingMemoryBound(to: Float.self)
      for i in 0..<count where p[i] > bestValue { bestValue = p[i]; best = i }
    default:
      let p = logits.dataPointer.assumingMemoryBound(to: UInt16.self)
      for i in 0..<count {
        let v = Self.half(p[i])
        if v > bestValue { bestValue = v; best = i }
      }
    }
    return best
  }

  private func prefill(_ args: [String: Any]) throws -> Int {
    guard let prefill else { throw Failure("not_loaded") }
    guard let bos = args["bos"] as? Int else { throw Failure("args") }
    let n = 256, l = 128
    let inputs: [String: MLFeatureValue] = [
      "pixel_values": MLFeatureValue(multiArray: try array(args, "pixel_values", [1, n, 768])),
      "pos_embeds": MLFeatureValue(multiArray: try array(args, "pos_embeds", [1, n, 768])),
      "bos_ids": MLFeatureValue(multiArray: try scalar(bos, shape: [1, 1])),
      "vis_attn_mask": MLFeatureValue(multiArray: try array(args, "vis_attn_mask", [1, 1, 1, n])),
      "unshuffle_idx": MLFeatureValue(multiArray: try array(args, "unshuffle_idx", [1, l * 4], int: true)),
      "dw_idx9": MLFeatureValue(multiArray: try array(args, "dw_idx9", [1, l * 9], int: true)),
      "cf_mask": MLFeatureValue(multiArray: try array(args, "cf_mask", [1, 8, l, l])),
      "dec_vis_mask": MLFeatureValue(multiArray: try array(args, "dec_vis_mask", [1, 1, 1, l])),
      "bos_mask": MLFeatureValue(multiArray: try array(args, "bos_mask", [1, 1, 1, l + 1])),
      "cos_vis": MLFeatureValue(multiArray: try array(args, "cos_vis", [1, l, 32])),
      "sin_vis": MLFeatureValue(multiArray: try array(args, "sin_vis", [1, l, 32])),
    ]
    let output = try autoreleasepool { try prefill.prediction(from: MLDictionaryFeatureProvider(dictionary: inputs)) }
    kCache = output.featureValue(for: "k_cache")?.multiArrayValue
    vCache = output.featureValue(for: "v_cache")?.multiArrayValue
    return try argmax(output)
  }

  private func decodeStep(_ args: [String: Any]) throws -> Int {
    guard let decode, let kCache, let vCache else { throw Failure("not_loaded") }
    guard let token = args["token"] as? Int, let slotIndex = args["slot"] as? Int,
          let mask = args["mask"] as? FlutterStandardTypedData else { throw Failure("args") }
    let c = 256
    let bias = try MLMultiArray(shape: [1, 1, 1, c] as [NSNumber], dataType: .float32)
    let slot = try MLMultiArray(shape: [1, 1, c, 1] as [NSNumber], dataType: .float32)
    let biasData = bias.dataPointer.assumingMemoryBound(to: Float.self)
    let slotData = slot.dataPointer.assumingMemoryBound(to: Float.self)
    mask.data.withUnsafeBytes { bytes in
      let values = bytes.bindMemory(to: Float.self)
      for i in 0..<c { biasData[i] = values[i] > 0 ? 0 : -10000; slotData[i] = i == slotIndex ? 1 : 0 }
    }
    let inputs: [String: MLFeatureValue] = [
      "input_ids": MLFeatureValue(multiArray: try scalar(token, shape: [1, 1])),
      "cos_step": MLFeatureValue(multiArray: try array(args, "cos", [1, 1, 32])),
      "sin_step": MLFeatureValue(multiArray: try array(args, "sin", [1, 1, 32])),
      "attn_bias": MLFeatureValue(multiArray: bias),
      "slot": MLFeatureValue(multiArray: slot),
      "k_cache": MLFeatureValue(multiArray: kCache),
      "v_cache": MLFeatureValue(multiArray: vCache),
    ]
    let output = try autoreleasepool { try decode.prediction(from: MLDictionaryFeatureProvider(dictionary: inputs)) }
    self.kCache = output.featureValue(for: "k_cache_out")?.multiArrayValue
    self.vCache = output.featureValue(for: "v_cache_out")?.multiArrayValue
    return try argmax(output)
  }
}
