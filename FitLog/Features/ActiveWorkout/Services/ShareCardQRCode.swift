//
//  ShareCardQRCode.swift
//  FitLog
//
//  On-device QR for the optional 9:16 share-card mark. No network and no extra SDK.
//

import Foundation
#if canImport(CoreImage)
import CoreImage
import CoreImage.CIFilterBuiltins
#endif
#if canImport(UIKit)
import UIKit
#endif

enum ShareCardQRCode {
    /// Encodes `url` as a QR bitmap. Nil when Core Image cannot build the filter output.
    static func makeCGImage(for url: URL, scale: CGFloat = 8) -> CGImage? {
        #if canImport(CoreImage)
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext(options: [.useSoftwareRenderer: false])
        return context.createCGImage(scaled, from: scaled.extent)
        #else
        return nil
        #endif
    }

    #if canImport(UIKit)
    static func makeImage(for url: URL, scale: CGFloat = 8) -> UIImage? {
        guard let cgImage = makeCGImage(for: url, scale: scale) else { return nil }
        return UIImage(cgImage: cgImage)
    }
    #endif
}
