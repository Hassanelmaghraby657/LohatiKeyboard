# Lohati: كيبورد عربي/إنجليزي للآيفون

سحب المسافة يمين أو شمال لتغيير اللغة، صف أرقام ثابت، رموز بالضغط المطول، هيستوري نسخ (نصوص فقط)، ترجمة عربي/إنجليزي، وإيموجي. واقتراح كلمات بالعربي والإنجليزي بيشتغل أوفلاين. الكيبورد بيقترح تصحيح الكلمة، ومش بيغيرها لوحده.

الحالة: 0.2، لسه ما اتبنتش بـ Xcode ولا اتجربت على جهاز.

## البناء من غير Mac
1. اعمل repository جديد على GitHub (public عشان دقائق البناء تكون مجانية).
2. ارفع كل محتويات المجلد، ومنها المجلد المخفي `.github`.
3. افتح Actions ← Build IPA، واستنى العلامة الخضرا.
4. نزّل `Lohati-ipa` من Artifacts وفك الضغط، هتلاقي `Lohati.ipa`.

## البناء بـ Mac
`brew install xcodegen && xcodegen generate && open Lohati.xcodeproj`

## التثبيت
1. على Windows ثبّت Sideloadly من sideloadly.io، ومعاه iTunes وiCloud من موقع Apple.
2. وصّل الآيفون بالكابل، واسحب `Lohati.ipa` على Sideloadly، واكتب Apple ID واضغط Start.
   لو ظهر خيار لإزالة الـ PlugIns/Extensions سيبه مقفول، لأن الكيبورد نفسه Extension.
3. الآيفون: Settings ← General ← VPN & Device Management ← اضغط Trust.
4. الآيفون: Settings ← Privacy & Security ← Developer Mode، وبعدها إعادة تشغيل.
5. افتح تطبيق Lohati واتبع خطوات التفعيل.

## الخصوصية
- هيستوري النسخ متخزن على الجهاز، وممكن يحتوي على باسورد لو نسخته. امسحه من نفس اللوحة.
- الكلمات اللي بيتعلمها منك بتتحفظ على الجهاز فقط. إيقاف «تعلّم كلماتي» من الإعدادات بيمسحها.
- الترجمة بتبعت النص لخدمة MyMemory عند الضغط على زر الترجمة فقط. ماتترجمش بيانات حساسة.

## المصادر
قوائم الكلمات في `Keyboard/Resources` مستخرجة ومفلترة من [wordfreq](https://github.com/rspeer/wordfreq) (Robyn Speer)، وبياناتها برخصة CC BY-SA 4.0.
