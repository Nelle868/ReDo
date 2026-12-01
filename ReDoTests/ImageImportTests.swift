import XCTest
import UIKit
@testable import ReDo

final class ImageImportTests: XCTestCase {
    private func image(_ size: CGSize, color: UIColor = .systemBlue, opaque: Bool = true) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height / 2))
        }
    }

    private func pdf(pages: Int, size: CGSize = CGSize(width: 612, height: 792)) -> Data {
        UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { ctx in
            for i in 0..<pages {
                ctx.beginPage()
                ("Page \(i + 1)" as NSString).draw(at: CGPoint(x: 72, y: 72),
                                                    withAttributes: [.font: UIFont.systemFont(ofSize: 24)])
            }
        }
    }

    private func pixelSize(_ jpeg: Data) -> CGSize {
        let image = UIImage(data: jpeg)!
        return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
    }

    func testPNGScreenshotImports() throws {
        let png = image(CGSize(width: 1179, height: 2556), opaque: false).pngData()!
        let jpeg = try ImageProcessing.combinedJPEG(from: [png])
        XCTAssertEqual(pixelSize(jpeg), CGSize(width: 1179, height: 2556))   // phone screenshot kept full size
        XCTAssertLessThanOrEqual(jpeg.count, ImageProcessing.maxBytes)
    }

    func testJPEGImports() throws {
        let jpg = image(CGSize(width: 800, height: 600)).jpegData(compressionQuality: 0.9)!
        XCTAssertEqual(pixelSize(try ImageProcessing.combinedJPEG(from: [jpg])), CGSize(width: 800, height: 600))
    }

    func testTallScreenshotStaysReadable() throws {
        // A full-page scrolling screenshot: sizing by the longest side would make it ~190 px wide.
        let tall = image(CGSize(width: 1170, height: 9000)).pngData()!
        let size = pixelSize(try ImageProcessing.combinedJPEG(from: [tall]))
        XCTAssertGreaterThan(size.width, 700)
        XCTAssertLessThanOrEqual(size.width * size.height, ImageProcessing.maxPixels + 10_000)
    }

    func testPDFPagesAreStacked() throws {
        let one = pixelSize(try ImageProcessing.combinedJPEG(from: [pdf(pages: 1)]))
        let three = pixelSize(try ImageProcessing.combinedJPEG(from: [pdf(pages: 3)]))
        XCTAssertGreaterThan(one.width, 1000)                      // rendered at ~2x for legibility
        XCTAssertGreaterThan(three.height, one.height * 2)
    }

    func testPDFPageCountIsCapped() throws {
        XCTAssertEqual(try ImageProcessing.pages(from: pdf(pages: 20)).count, ImageProcessing.maxPages)
    }

    func testMultipleFilesStackInOrder() throws {
        let a = image(CGSize(width: 600, height: 400)).pngData()!
        let b = pdf(pages: 1)
        let size = pixelSize(try ImageProcessing.combinedJPEG(from: [a, b]))
        XCTAssertGreaterThan(size.height, 400)
    }

    func testOutputStaysUnderBucketLimit() throws {
        // Noise compresses badly; the encoder must still get under 2 MB.
        let size = CGSize(width: 1600, height: 3000)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let noisy = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            for y in stride(from: 0, to: Int(size.height), by: 4) {
                for x in stride(from: 0, to: Int(size.width), by: 4) {
                    UIColor(white: CGFloat.random(in: 0...1), alpha: 1).setFill()
                    ctx.fill(CGRect(x: x, y: y, width: 4, height: 4))
                }
            }
        }
        let jpeg = try ImageProcessing.combinedJPEG(from: [noisy.pngData()!])
        XCTAssertLessThanOrEqual(jpeg.count, ImageProcessing.maxBytes)
    }

    func testUnreadableFileThrows() {
        XCTAssertThrowsError(try ImageProcessing.combinedJPEG(from: [Data("not an image".utf8)]))
        XCTAssertThrowsError(try ImageProcessing.combinedJPEG(from: []))
    }

    func testDetectsPDF() {
        XCTAssertTrue(ImageProcessing.isPDF(pdf(pages: 1)))
        XCTAssertFalse(ImageProcessing.isPDF(image(CGSize(width: 10, height: 10)).pngData()!))
    }
}
