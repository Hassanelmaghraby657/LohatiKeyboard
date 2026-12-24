import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Translation)
import Translation
#endif

/// Translates the newest text shortly after typing pauses. Apple's on-device engine first, then online.
@MainActor
final class LiveTranslator {
    enum Outcome {
        case translated(String, onDevice: Bool)
        case failed(String)
    }

    private var task: Task<Void, Never>?
    private var deviceWorks: Bool?

    func submit(_ text: String, immediately: Bool, allowOnline: Bool, done: @escaping (Outcome) -> Void) {
        task?.cancel()
        // Online requests wait longer, to spare the free daily allowance.
        let pause: Double = immediately ? 0 : (deviceWorks == false ? 0.8 : 0.35)
        task = Task { [weak self] in
            if pause > 0 { try? await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000)) }
            guard !Task.isCancelled, let self else { return }
            let outcome = await self.translate(text, allowOnline: allowOnline)
            guard !Task.isCancelled else { return }
            done(outcome)
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }

    /// Languages may have been downloaded since the last try.
    func recheckDevice() { deviceWorks = nil }

    private func translate(_ text: String, allowOnline: Bool) async -> Outcome {
        if deviceWorks != false {
            let result = await Self.onDevice(text)
            if Task.isCancelled { return .failed("") }
            deviceWorks = result != nil
            if let result { return .translated(result, onDevice: true) }
        }
        guard allowOnline else { return .failed("افتح تطبيق Lohati ونزّل لغات الترجمة") }
        guard text.utf8.count <= Translator.maxBytes, let url = Translator.requestURL(for: text) else {
            return .failed("النص طويل على الترجمة أونلاين. نزّل اللغات من تطبيق Lohati")
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            switch Translator.parse(data) {
            case .success(let result): return .translated(result, onDevice: false)
            case .failure(let failure): return .failed(failure.message)
            }
        } catch {
            return .failed("مفيش اتصال، أو «السماح بالوصول الكامل» مقفول")
        }
    }

    private static func onDevice(_ text: String) async -> String? {
        #if canImport(Translation) && compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let arabic = Locale.Language(identifier: "ar")
            let english = Locale.Language(identifier: "en")
            let fromArabic = Translator.isArabic(text)
            let source = fromArabic ? arabic : english
            let target = fromArabic ? english : arabic
            guard await LanguageAvailability().status(from: source, to: target) == .installed else { return nil }
            let session = TranslationSession(installedSource: source, target: target)
            return try? await session.translate(text).targetText
        }
        #endif
        return nil
    }
}
