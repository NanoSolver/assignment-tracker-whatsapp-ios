import Foundation
import Vision
import PDFKit
import UIKit
import ImageIO

enum DocumentText {
    enum Failure: LocalizedError {
        case size, unreadable, pages
        var errorDescription:String? {
            switch self {
            case .size: return "Choose a file under 15 MB."
            case .unreadable: return "No readable text found. Try a clearer image or paste the text."
            case .pages: return "Select a PDF with 20 pages or fewer."
            }
        }
    }

    static func extract(_ data:Data, type:String) throws -> String {
        guard data.count <= 15_000_000 else { throw Failure.size }
        let text:String
        switch type {
        case "pdf":
            guard let pdf = PDFDocument(data:data), !pdf.isLocked else { throw Failure.unreadable }
            guard pdf.pageCount <= 20 else { throw Failure.pages }
            var parts:[String] = []
            for i in 0..<pdf.pageCount {
                guard let page = pdf.page(at:i) else { continue }
                let raw = page.string?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
                if !raw.isEmpty { parts.append(raw) }
                else if let image = page.thumbnail(of:CGSize(width:1500,height:2000),for:.mediaBox).cgImage {
                    parts.append(try recognize(image))
                }
            }
            text = parts.joined(separator:"\n")
        case "image":
            let options:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:2600]
            guard let source = CGImageSourceCreateWithData(data as CFData,nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else { throw Failure.unreadable }
            text = try recognize(image)
        default: text = String(data:data,encoding:.utf8) ?? ""
        }
        guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw Failure.unreadable }
        return text
    }

    private static func recognize(_ image:CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
        return request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n") ?? ""
    }
}
