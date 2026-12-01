import UIKit
import PDFKit
import UniformTypeIdentifiers

nonisolated enum ImageProcessing {
    /// Longest edge allowed for the *shorter* side of a stored image. Sizing by
    /// width (not the longest side) keeps tall screenshots and PDF pages legible.
    static let maxWidth: CGFloat = 1600
    /// Pixel budget so very tall images (full-page screenshots, stacked PDFs)
    /// stay small enough to store and grade.
    static let maxPixels: CGFloat = 6_000_000
    /// The storage bucket rejects objects over 2 MB; stay under it.
    static let maxBytes = 1_800_000
    /// Max pages read from one PDF / images combined in one pick.
    static let maxPages = 6

    /// File types users can upload from Files / drag and drop.
    static let importTypes: [UTType] = [.pdf, .png, .jpeg, .heic, .image]

    /// Normalizes any picked/scanned image (HEIC, PNG, JPG, huge JPEG) into a
    /// compact JPEG. Problem + solution images count against the user's cloud
    /// storage allotment (AccountService.quotaBytes), so keep them small.
    static func normalizedJPEG(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return normalizedJPEG(image)
    }

    static func normalizedJPEG(_ image: UIImage) -> Data? {
        let pixelSize = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixelSize.width > 0, pixelSize.height > 0 else { return nil }
        var scale = fitScale(for: pixelSize, maxWidth: maxWidth, maxPixels: maxPixels)
        // Shrink quality first, then size, until it fits under the byte cap.
        for _ in 0..<6 {
            let rendered = render(image, pixelSize: pixelSize, scale: scale)
            for quality in [0.7, 0.55, 0.4] {
                if let data = rendered.jpegData(compressionQuality: quality), data.count <= maxBytes {
                    return data
                }
            }
            scale *= 0.8
        }
        return render(image, pixelSize: pixelSize, scale: scale).jpegData(compressionQuality: 0.4)
    }

    /// Scale factor (≤ 1) that caps the shorter side at `maxWidth` and the total area at `maxPixels`.
    static func fitScale(for size: CGSize, maxWidth: CGFloat, maxPixels: CGFloat) -> CGFloat {
        let shortSide = min(size.width, size.height)
        let byWidth = maxWidth / max(shortSide, 1)
        let byArea = (maxPixels / max(size.width * size.height, 1)).squareRoot()
        return min(1, byWidth, byArea)
    }

    private static func render(_ image: UIImage, pixelSize: CGSize, scale: CGFloat) -> UIImage {
        let size = CGSize(width: max(1, (pixelSize.width * scale).rounded()),
                          height: max(1, (pixelSize.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()                 // transparent PNGs → white, not black
            ctx.fill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    // MARK: Import (screenshots, JPG/JPEG/PNG/HEIC, PDF)

    enum ImportError: LocalizedError {
        case unreadable, empty
        var errorDescription: String? {
            switch self {
            case .unreadable: return "That file couldn't be read. Use a PDF, JPG, JPEG, or PNG."
            case .empty: return "That PDF has no pages."
            }
        }
    }

    /// Decodes raw file data (an image or a PDF) into page images.
    static func pages(from data: Data) throws -> [UIImage] {
        if isPDF(data) {
            guard let document = PDFDocument(data: data) else { throw ImportError.unreadable }
            guard document.pageCount > 0 else { throw ImportError.empty }
            return (0..<min(document.pageCount, maxPages)).compactMap { index in
                document.page(at: index).map(renderPDFPage)
            }
        }
        guard let image = UIImage(data: data) else { throw ImportError.unreadable }
        return [image]
    }

    /// Combines one or more files (screenshots, photos, PDFs) into one stored
    /// JPEG: pages are stacked top to bottom in the order given.
    static func combinedJPEG(from files: [Data]) throws -> Data {
        var images: [UIImage] = []
        for file in files {
            images += try pages(from: file)
            if images.count >= maxPages { break }
        }
        guard let stacked = stack(Array(images.prefix(maxPages))),
              let jpeg = normalizedJPEG(stacked) else { throw ImportError.unreadable }
        return jpeg
    }

    static func isPDF(_ data: Data) -> Bool {
        data.prefix(1024).range(of: Data("%PDF-".utf8)) != nil
    }

    /// Renders a PDF page at ~2x so small print stays readable.
    private static func renderPDFPage(_ page: PDFPage) -> UIImage {
        let bounds = page.bounds(for: .mediaBox)
        let rotated = page.rotation % 180 != 0
        let pointSize = rotated ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        let scale = min(2, maxWidth / max(pointSize.width, 1))
        let size = CGSize(width: (pointSize.width * scale).rounded(), height: (pointSize.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let cg = ctx.cgContext
            cg.translateBy(x: 0, y: size.height)
            cg.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: cg)
        }
    }

    /// Stacks multi-page document scans into one tall image.
    static func stack(_ pages: [UIImage]) -> UIImage? {
        guard let first = pages.first else { return nil }
        guard pages.count > 1 else { return first }
        let width = pages.map { $0.size.width * $0.scale }.max() ?? first.size.width
        let heights = pages.map { $0.size.height * width / max($0.size.width, 1) }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: heights.reduce(0, +)),
                                       format: format).image { _ in
            var y: CGFloat = 0
            for (page, height) in zip(pages, heights) {
                page.draw(in: CGRect(x: 0, y: y, width: width, height: height))
                y += height
            }
        }
    }
}

/// Decodes and caches downsampled images so lists don't decode full photos.
final class ThumbnailCache {
    static let shared = ThumbnailCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(for data: Data, key: String, maxPixel: CGFloat) -> UIImage? {
        let cacheKey = "\(key)-\(Int(maxPixel))-\(data.count)" as NSString
        if let hit = cache.object(forKey: cacheKey) { return hit }
        guard let full = UIImage(data: data) else { return nil }
        let longest = max(full.size.width, full.size.height)
        let scale = min(1, maxPixel / max(longest, 1))
        let target = CGSize(width: full.size.width * scale, height: full.size.height * scale)
        let thumb = full.preparingThumbnail(of: target) ?? full
        cache.setObject(thumb, forKey: cacheKey)
        return thumb
    }
}
