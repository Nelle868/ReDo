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

/// A grader that sends the problem, solution and attempt to the Google Gemini API.
///
/// Each call to ``grade(problem:solution:attempt:)`` makes one `generateContent`
/// request over `URLSession`, with temperature 0 and a JSON response schema that
/// limits the verdict to the four ``Verdict`` values.
struct GeminiGrader: Grading {
    /// The Gemini model each request is sent to.
    // Set in section 5, step 3, from the live models list
    static let model = "gemini-3.8-flash"

    /// The Gemini API key, sent in the `x-goog-api-key` header.
    let apiKey: String

    /// Creates a grader using the `GEMINI_API_KEY` value in the app bundle's `Secrets.plist`.
    ///
    /// - Throws: ``GraderError/missingKey`` if `Secrets.plist` is missing, can't
    ///   be read, or has no non-empty `GEMINI_API_KEY` string.
    nonisolated init() throws {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url),
              let key = dict["GEMINI_API_KEY"] as? String, !key.isEmpty
        else { throw GraderError.missingKey }
        self.apiKey = key
    }

    /// The grading instructions sent as the first part of every request.
    ///
    /// It defines the four verdicts, including the rules for code, and asks for
    /// 1–2 sentences of feedback that point to the first mistake.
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

    /// Builds the request parts for one grading call (exposed for tests).
    ///
    /// The parts are the ``prompt``, then for each of the problem, reference
    /// solution and attempt: a `=== LABEL ===` text marker, the text if there is
    /// any, and the image if there is one. Images are scaled with
    /// ``shrink(_:maxWidth:maxPixels:)`` and base64-encoded as JPEG.
    ///
    /// - Parameters:
    ///   - problem: The saved problem.
    ///   - solution: The saved reference solution.
    ///   - attempt: The user's attempt.
    /// - Returns: The `parts` array for the request's `contents`.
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

    /// Sends one grading request to Gemini and decodes the verdict.
    ///
    /// The request times out after 60 seconds.
    ///
    /// - Parameters:
    ///   - problem: The saved problem.
    ///   - solution: The saved reference solution.
    ///   - attempt: The user's attempt.
    /// - Returns: The verdict and feedback Gemini returned.
    /// - Throws: ``GraderError/rateLimited`` for HTTP 429 or 503;
    ///   ``GraderError/badResponse`` for any other non-200 status, a response
    ///   that isn't HTTP, or no candidates; a `URLError` for network failures;
    ///   or a `DecodingError` if the response or its JSON text doesn't decode.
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

    /// Scales an image down and re-encodes it as JPEG at quality 0.7.
    ///
    /// The shorter side is limited to `maxWidth` and the total area to
    /// `maxPixels`. Images are never scaled up.
    ///
    /// - Parameters:
    ///   - data: The encoded image.
    ///   - maxWidth: The largest allowed length of the shorter side, in pixels.
    ///   - maxPixels: The largest allowed width × height.
    /// - Returns: The JPEG data, or `data` unchanged if it can't be decoded as an
    ///   image or encoded as JPEG.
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
