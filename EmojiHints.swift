import Foundation

enum EmojiHints {
    private static let source: [(String, String)] = [
        ("😂", "ههه هههه ههههه هههههه ضحك بضحك نكته haha hahaha lol lmao funny laugh"),
        ("❤️", "حب بحبك احبك حبيبي حبيبتي قلبي love heart"), ("😘", "بوسه قبلاتي kiss kisses"),
        ("😍", "جميل جميله روعه يجنن beautiful gorgeous"), ("😊", "سعيد مبسوط فرحان happy glad smile"),
        ("😢", "حزين زعلان حزن sad sorry"), ("😭", "بعيط ابكي cry crying"), ("😡", "غضبان متعصب عصبي angry mad"),
        ("😴", "نوم نايم هنام تصبح نعسان sleep sleepy tired night"), ("🤔", "افكر بفكر think thinking hmm"),
        ("😎", "جامد cool"), ("😱", "مصدوم صدمه shocked omg"), ("🤒", "مريض تعبان عيان sick ill"),
        ("🙏", "شكرا متشكر ممنون لوسمحت thanks thank please"), ("👍", "تمام اوك اوكي ماشي موافق ok okay good agree"),
        ("👌", "ممتاز مظبوط perfect excellent"), ("👏", "برافو احسنت bravo"), ("💪", "قوي قوه شد strong gym جيم"),
        ("👋", "اهلا هاي مرحبا سلام باي hello hi hey bye"), ("🤝", "اتفقنا اتفاق deal agreement"),
        ("🤲", "دعاء يارب امين ادعيلي pray ameen"), ("🎉", "مبروك مبارك تهانينا congrats congratulations party"),
        ("🎂", "ميلاد عيدميلاد birthday"), ("🎁", "هديه gift present"), ("🌙", "رمضان هلال ramadan moon"),
        ("🕌", "مسجد جامع صلاه الجمعه mosque prayer"), ("🕋", "مكه الكعبه عمره حج umrah hajj"),
        ("☀️", "شمس صباح حر sun sunny morning"), ("🌧️", "مطر rain rainy"), ("❄️", "برد ثلج cold snow"),
        ("🌹", "ورده ورد rose flower"), ("☕", "قهوه coffee"), ("🍵", "شاي tea"), ("🍽️", "اكل غدا عشا فطار food lunch dinner breakfast"),
        ("🍕", "بيتزا pizza"), ("🍔", "برجر burger"), ("🍗", "فراخ دجاج chicken"), ("🍫", "شوكولاته chocolate"),
        ("🚗", "عربيه سياره طريق car drive driving"), ("✈️", "سفر مسافر طياره flight travel trip"), ("🏠", "بيت البيت home house"),
        ("💼", "شغل عمل دوام work job office"), ("📞", "مكالمه اتصل كلمني call phone"), ("📱", "موبايل جوال تليفون mobile"),
        ("💻", "لابتوب كمبيوتر laptop computer code"), ("📧", "ايميل email mail"), ("📅", "موعد اجتماع meeting date"),
        ("⏰", "ساعه وقت متاخر time late alarm"), ("💰", "فلوس مال راتب money salary"), ("🛒", "سوق تسوق shopping"),
        ("📍", "مكان لوكيشن موقع location"), ("🔥", "نار حماس fire lit"), ("💡", "فكره idea"), ("✅", "خلاص خلصت done finished"),
        ("❌", "غلط ممنوع wrong"), ("⚽", "كوره ماتش football match soccer"), ("🎮", "بلايستيشن game gaming"),
        ("🎵", "اغنيه موسيقي music song"), ("📚", "مذاكره كتاب امتحان study book exam"), ("👑", "ملك king queen"),
        ("🚀", "انطلاق launch"), ("⭐", "نجمه star"), ("💍", "خطوبه خاتم ring engagement"), ("👶", "بيبي baby")
    ]
    private static let table: [String: String] = {
        var t: [String: String] = [:]
        for (emoji, words) in source {
            for w in words.split(separator: " ") { t[Suggester.normalize(String(w))] = emoji }
        }
        return t
    }()
    private static let all = Set(source.map(\.0))

    static func match(_ word: String?) -> String? { word.flatMap { table[Suggester.normalize($0)] } }
    static func isEmoji(_ s: String) -> Bool { all.contains(s) }
}
