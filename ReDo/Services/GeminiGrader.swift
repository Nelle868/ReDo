import Foundation
import UIKit

enum GraderError: LocalizedError {
    case rateLimited, badResponse, missingKey

    var errorDescription: String? {
        switch self {
        case .rateLimited: return "Grader is busy. Try again in a minute."
        case .badResponse: return "Couldn't grade this one. Try again."
        case .missingKey:  return "Missing Gemini API key."
        }
    }
}

struct GeminiGrader: Grading {
    // Set in section 5, step 3, from the live models list
    static let model = "gemini-3.8-flash"

    let apiKey: String

    nonisolated init() throws {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url),
              let key = dict["GEMINI_API_KEY"] as? String, !key.isEmpty
        else { throw GraderError.missingKey }
        self.apiKey = key
    }

    static let prompt = """
    You are grading someone's redo of a problem they previously got wrong. It could come from \
    anywhere: a class or exam, a coding practice site like LeetCode, interview prep, or self-study.
    You get three parts: the PROBLEM, the REFERENCE SOLUTION, and their ATTEMPT. Each part may be \
    a photo, typed text, or both. Code may be in any programming language, not necessarily the \
    reference's language.

    Return a verdict:
    - "correct": reaches the right result by sound reasoning; equivalent forms and different valid \
    methods are fine. For code: it would pass every test case, including edge cases, with time \
    complexity no worse than the reference requires.
    - "partial": right approach, but a small slip (arithmetic/algebra error, off-by-one, missed \
    edge case, minor bug) or a missing piece; for code, also a working but clearly less efficient \
    approach than the problem calls for.
    - "incorrect": wrong approach or wrong result.
    - "invalid": the attempt is blank, unreadable, for a different problem, or just a copy of the \
    reference solution.

    feedback: 1-2 sentences. If not correct, point to the first mistake (for code, a failing input \
    if you can). Do not restate the full solution.
    """

    /// Request parts for one grading call (exposed for tests).
    static func parts(problem: GradingContent, solution: GradingContent,
                      attempt: GradingContent) -> [[String: Any]] {
        var parts: [[String: Any]] = [["text": prompt]]
        for (label, content) in [("PROBLEM", problem), ("REFERENCE SOLUTION", solution), ("ATTEMPT", attempt)] {
            parts.append(["text": "=== \(label) ==="])
            if !content.text.isEmpty { parts.append(["text": content.text]) }
            if let image = content.image { parts.append(imagePart(image)) }
        }
        return parts
    }

    func grade(problem: GradingContent, solution: GradingContent,
               attempt: GradingContent) async throws -> GradeResult {
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(Self.model):generateContent")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 60

        let body: [String: Any] = [
            "contents": [[
                "parts": Self.parts(problem: problem, solution: solution, attempt: attempt)
            ]],
            "generationConfig": [
                "temperature": 0,
                "responseMimeType": "application/json",
                "responseSchema": [
                    "type": "OBJECT",
                    "properties": [
                        "verdict": ["type": "STRING",
                                    "enum": ["correct", "partial", "incorrect", "invalid"]],
                        "feedback": ["type": "STRING"]
                    ],
                    "required": ["verdict", "feedback"]
                ]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GraderError.badResponse }
        if http.statusCode == 429 || http.statusCode == 503 { throw GraderError.rateLimited }  // 503 = model overloaded
        guard http.statusCode == 200 else { throw GraderError.badResponse }

        struct Envelope: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable { let text: String? }
                    let parts: [Part]
                }
                let content: Content
            }
            let candidates: [Candidate]
        }

        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        guard let text = envelope.candidates.first?.content.parts.compactMap(\.text).joined(),
              let json = text.data(using: .utf8)
        else { throw GraderError.badResponse }

        return try JSONDecoder().decode(GradeResult.self, from: json)
    }

    private static func imagePart(_ data: Data) -> [String: Any] {
        ["inlineData": ["mimeType": "image/jpeg",
                        "data": Self.shrink(data).base64EncodedString()]]
    }

    // Keeps uploads small to stay under free-tier token limits
    // Sized by the shorter side + an area cap so tall screenshots stay readable.
    static func shrink(_ data: Data, maxWidth: CGFloat = 1280, maxPixels: CGFloat = 4_000_000) -> Data {
        guard let image = UIImage(data: data) else { return data }
        let scale = ImageProcessing.fitScale(for: image.size, maxWidth: maxWidth, maxPixels: maxPixels)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.7) ?? data
    }
}
