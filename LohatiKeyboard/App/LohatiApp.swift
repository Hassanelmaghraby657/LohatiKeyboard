import SwiftUI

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
    var body: some View {
        NavigationView {
            Form {
                Section("التفعيل") {
                    ForEach(steps.indices, id: \.self) { i in
                        Text("\(i + 1). \(steps[i])")
                    }
                }
                Section("تجربة") {
                    TextField("اكتب هنا", text: $text, axis: .vertical).lineLimit(3...6)
                }
                Section("الخصوصية") {
                    Text("هيستوري النسخ محفوظ على الجهاز فقط. عند الضغط على زر الترجمة يُرسل النص المطلوب ترجمته إلى خدمة MyMemory.")
                }
            }
            .navigationTitle("Lohati")
        }
        .navigationViewStyle(.stack)
        .environment(\.layoutDirection, .rightToLeft)
    }
}
