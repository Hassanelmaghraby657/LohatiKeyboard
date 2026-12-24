import Foundation

/// Free, key-less translation through MyMemory, used when Apple's on-device languages are missing.
enum Translator {
    struct Failure: Error { let message: String }
    static let maxBytes = 500

    static func isArabic(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
    }

    static func requestURL(for text: String) -> URL? {
        var c = URLComponents(string: "https://api.mymemory.translated.net/get")!
        c.queryItems = [
            URLQueryItem(name: "q", value: text),
            URLQueryItem(name: "langpair", value: isArabic(text) ? "ar|en" : "en|ar")
        ]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    static func parse(_ data: Data) -> Result<String, Failure> {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return .failure(Failure(message: "رد غير مفهوم من خدمة الترجمة"))
        }
        let status = (json["responseStatus"] as? Int) ?? Int(json["responseStatus"] as? String ?? "") ?? 0
        guard status == 200, let body = json["responseData"] as? [String: Any],
              let result = body["translatedText"] as? String, !result.isEmpty else {
            return .failure(Failure(message: status == 429 ? "خلص الحد اليومي المجاني للترجمة" : "الترجمة فشلت، جرّب تاني"))
        }
        // A used-up quota can also arrive as a "translation".
        if result.hasPrefix("MYMEMORY WARNING") {
            return .failure(Failure(message: "خلص الحد اليومي المجاني للترجمة"))
        }
        return .success(result)
    }
}
