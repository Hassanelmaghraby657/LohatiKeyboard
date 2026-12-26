import SwiftUI
import UIKit
#if canImport(Translation)
import Translation
#endif

@main
struct LohatiApp: App {
    var body: some Scene { WindowGroup { SetupView() } }
}

struct SetupView: View {
    @State private var text = ""
    private let steps = [
        "افتح الإعدادات ← عام ← لوحة المفاتيح ← لوحات المفاتيح ← إضافة لوحة مفاتيح جديدة، واختار Lohati.",
        "اضغط على Lohati في نفس القائمة وفعّل «السماح بالوصول الكامل» عشان النسخ والترجمة والاهتزاز.",
        "لو ظهرت رسالة لصق كل مرة: الإعدادات ← التطبيقات ← Lohati ← اللصق من تطبيقات أخرى ← سماح.",
        "جرّب هنا: اضغط مطولًا على 🌐 واختار Lohati."
    ]
    private let codeSteps = [
        "افتح تطبيق «الاختصارات» ← تبويب «الأتمتة» (Automation) ← علامة +، واختار «رسالة» (Message).",
        "في «الرسالة تحتوي على» (Message Contains) اكتب: رمز. واختار «تشغيل فورًا» (Run Immediately)، وبعدها «التالي».",
        "اختار أتمتة فارغة جديدة، وضيف إجراء «نص» (Text)، وحط جواه المتغير «مُدخل الاختصار» (Shortcut Input).",
        "ضيف بعده إجراء «نسخ إلى الحافظة» (Copy to Clipboard)، واحفظ.",
        "كرر نفس الخطوات بكلمة code، وبعدها OTP، عشان الرسايل الإنجليزي."
    ]
    @State private var copied = false
    var body: some View {
        NavigationView {
            Form {
                Section("التفعيل") {
                    ForEach(steps.indices, id: \.self) { i in
                        Text("\(i + 1). \(steps[i])")
                    }
                }
                #if canImport(Translation)
                if #available(iOS 18.0, *) { LanguageDownload() }
                #endif
                Section("إيميلك ورقمك في الاقتراحات") {
                    Text("من الكيبورد: الإعدادات ← بياناتي ← إضافة. وأي إيميل أو رقم تليفون تكتبه مرتين بيتضاف لوحده.")
                    Text("بيظهر من أول حرفين أو رقمين. اضغط عليه مطولًا في الاقتراحات عشان تمسحه.")
                }
                Section("كود التحقق (OTP) فوق الحروف") {
                    ForEach(codeSteps.indices, id: \.self) { i in
                        Text("\(i + 1). \(codeSteps[i])")
                    }
                    if let shortcuts = URL(string: "shortcuts://") {
                        Link("افتح تطبيق الاختصارات", destination: shortcuts)
                    }
                }
                Section("تجربة") {
                    Button(copied ? "✅ اتنسخت. اضغط في الخانة تحت" : "انسخ رسالة كود تجريبية") {
                        UIPasteboard.general.string = "رمز التحقق الخاص بك هو 482913 ولا تشاركه مع أحد"
                        copied = true
                    }
                    TextField("اكتب هنا", text: $text, axis: .vertical).lineLimit(3...6)
                }
                Section("الخصوصية") {
                    Text("هيستوري النسخ وبياناتي محفوظين على الجهاز فقط، والرسايل اللي فيها كود تحقق ما بتتحفظش فيه. الترجمة بتتم على الجهاز بعد تنزيل اللغات. لو اللغات مش متنزلة، النص اللي بتكتبه في مربع الترجمة بيتبعت لخدمة MyMemory، وتقدر تقفل ده من إعدادات الكيبورد.")
                }
            }
            .navigationTitle("Lohati")
        }
        .navigationViewStyle(.stack)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

#if canImport(Translation)
/// Downloads Apple's Arabic and English packs, which the keyboard then uses offline.
@available(iOS 18.0, *)
struct LanguageDownload: View {
    @State private var configuration: TranslationSession.Configuration?
    @State private var status = "جاري الفحص…"
    private static let arabic = Locale.Language(identifier: "ar")
    private static let english = Locale.Language(identifier: "en")

    var body: some View {
        Section("الترجمة الفورية") {
            Text(status)
            Button("تنزيل العربي والإنجليزي") {
                if configuration == nil {
                    configuration = TranslationSession.Configuration(source: Self.arabic, target: Self.english)
                } else {
                    configuration?.invalidate()
                }
            }
            .translationTask(configuration) { session in
                do {
                    try await session.prepareTranslation()
                    await refresh()
                } catch {
                    status = "التنزيل ما كملش. اتأكد إن تطبيق Translate بتاع Apple موجود، وجرّب تاني."
                }
            }
            .task { await refresh() }
        }
    }

    private func refresh() async {
        switch await LanguageAvailability().status(from: Self.arabic, to: Self.english) {
        case .installed: status = "✅ اللغات جاهزة، والترجمة على الجهاز"
        case .supported: status = "نزّل اللغات عشان الترجمة تبقى أسرع ومن غير إنترنت"
        case .unsupported: status = "الترجمة على الجهاز مش مدعومة هنا"
        @unknown default: status = ""
        }
    }
}
#endif
