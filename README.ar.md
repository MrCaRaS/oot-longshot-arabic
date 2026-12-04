<div dir="rtl">

<div align="center">

# أداة تثبيت وتفعيل التعريب العربي للعبة Ocarina of Time على Longshot

*إصلاح اتجاه الكتابة (RTL) الأصلي ومثبّت ثنائي اللغة لتعريب هشام للعبة The Legend of Zelda: Ocarina of Time (Switch 2) على منفذ Longshot.*

[English](README.md) • **العربية**

[![Latest Release](https://img.shields.io/github/v/release/MrCaRaS/oot-longshot-arabic?style=flat-square&color=blue&label=Latest%20Release)](https://github.com/MrCaRaS/oot-longshot-arabic/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/MrCaRaS/oot-longshot-arabic/total?style=flat-square&color=success&label=Downloads)](https://github.com/MrCaRaS/oot-longshot-arabic/releases)
[![License](https://img.shields.io/github/license/MrCaRaS/oot-longshot-arabic?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%20x64-0078D6?style=flat-square)](https://github.com/MrCaRaS/oot-longshot-arabic)
[![Longshot](https://img.shields.io/badge/Longshot-v3.2.0%2B-D4AF37?style=flat-square)](https://github.com/MrCaRaS/oot-longshot-arabic)

### [تحميل آخر إصدار (`OOT-Longshot-Arabic-v1.1.0.zip`)](https://github.com/MrCaRaS/oot-longshot-arabic/releases/latest)

</div>

---

> [!IMPORTANT]
> **احتفظ بملف `.nup` نظيفاً!**  
> **لا** تشغّل ملف `Arabic_Hesham_Zelda_OoT\Install.bat` على ملف `.nup` الخاص باللعبة! يحتاج Longshot إلى ملف `.nup` أصلي غير معدّل (v1.1.1). إذا قمت بتعديل ملف `.nup` مسبقاً، شغّل `Uninstall.bat` الخاص بهشام أولاً لاستعادته قبل استخدام Longshot.

---

## جدول التوافق

| المكوّن | النسخة المدعومة |
|---|---|
| **اللعبة** | The Legend of Zelda: Ocarina of Time (Switch 2) — **التحديث v1.1.1** |
| **المنفذ / المحاكي** | **Longshot** الإصدار `v3.2.0+` |
| **نظام التشغيل** | **Windows 10 / 11 (x64)** |
| **ملفات الحفظ (Saves)** | **آمنة 100%** (لا يتم لمس مجلد `LongshotLauncher-data\user\save` نهائياً) |

---

## البدء السريع (3 خطوات)

1. **تحميل التعريب الرسمي من هشام:**  
   حمّل حزمة التعريب الرسمية من موقع **[arabichesham.com](https://arabichesham.com/games/the-legend-of-zelda-ocarina-of-time)** وفك ضغطها محلياً (بحيث تحتوي على مجلد `tools\patch.json` ومجلد `data\`).
2. **تشغيل المثبّت ثنائي اللغة:**  
   حمّل ملف **`OOT-Longshot-Arabic-v1.1.0.zip`** من [صفحة الإصدارات](https://github.com/MrCaRaS/oot-longshot-arabic/releases/latest)، وفك ضغطه، ثم انقر مرتين على **`Launch-GUI.bat`**.  
   *(إذا ظهر تحذير Windows SmartScreen عند التشغيل الأول، اضغط **More info** ← **Run anyway**.)*
3. **التثبيت وإعادة البناء مرة واحدة:**  
   اضغط **تثبيت التعريب** ← اضغط **فتح Longshot Launcher** ← اضغط **Rebuild** مرة واحدة فقط ← انتظر تحوّل **مراقب البناء المباشر** إلى اللون الأخضر (**RTL مفعّل — التعريب جاهز للعب!**) ← اضغط **تشغيل اللعبة**!

---

## الاستخدام النصي البديل (CLI)

- **التثبيت:** شغّل **`Install.bat`** (أو `Install-Arabic-Longshot.ps1` عبر PowerShell)، ثم افتح Longshot Launcher واضغط **Rebuild** مرة واحدة.
- **إزالة التثبيت:** شغّل **`Uninstall.bat`** (أو `Uninstall-Arabic-Longshot.ps1` أو زر **إزالة التعريب** من الواجهة) لحذف مجلد `mods\Arabic_OoT\`، ثم اضغط **Rebuild** مرة واحدة في Longshot Launcher لإزالة باتش الـ RTL من نسخة اللعبة.

---

## بناء النسخة المستقلة للمطورين (`Portable EXE`)

لبناء أداة تثبيت مستقلة (`Arabic Installer.exe`) تحتوي على فروقات zstd الثنائية من نسختك المحلية:

```powershell
python portable\build.py `
  --build "<path-to-Longshot-build>" `
  --translation "<path-to-Arabic_Hesham_Zelda_OoT>" `
  --zstd-dll "<path-to-libzstd.dll>" `
  --zstd-license "<path-to-Zstandard-LICENSE.txt>" `
  --output "dist\OOT-Arabic-Portable-v1.3.0-win-x64.zip"
```

يتطلب Python (حزمة `zstandard`) ومترجم .NET Framework 4 (`csc.exe`). لا يحتوي الأرشيف الناتج على أي ملفات لعبة محمية بحقوق النشر.

---

## كيف يعمل إصلاح اتجاه الكتابة (RTL)؟

يقوم Longshot بترجمة شيفرة Switch 2 مسبقاً إلى `longshot.exe`، لذلك لا يقبل ملفات `exefs\main` كاملة وقت التشغيل، بل يقرأ ملفات الباتش `.ips` و `.pchtxt` داخل `mods\<ModName>\exefs\` أثناء عملية **Rebuild**، إلى جانب ملفات RomFS في `mods\<ModName>\romfs\`.

تقوم هذه الأداة بالخطوات التالية تلقائياً:
1. نسخ ملفات التعريب الثمانية (`Font2`، `Mals`، `System\Resource`، `UI\Layout2Archive`) إلى `mods\Arabic_OoT\romfs\` والتحقق من بصمة SHA-256 لكل ملف.
2. مقارنة مقطع `.text` بين `.longshot_exefs\main` الأصلي و `Arabic_Hesham_Zelda_OoT\data\main` (مع التحقق من ترويسة `NSO0` وتطابق `Module ID`) لتوليد ملف `mods\Arabic_OoT\exefs\arabic_rtl.pchtxt`.
3. ضبط `language.txt` على `en-US` وتفعيل `local/Arabic_OoT` تلقائياً في `mods.json`، ثم مراقبة `exefs_patches.txt` حتى اكتمال **Rebuild**.

---

## الأسئلة الشائعة وحل المشاكل

- **اللعبة ما زالت تعرض النصوص بالإنجليزية:**  
  يحمل Longshot نصوص `USen.Product.110.sarc.zs` فقط عندما تكون لغة اللعبة `en-US`. تأكد من ضبط `language.txt` داخل مجلد نسخة Longshot على `en-US` (تتحقق الواجهة من ذلك تلقائياً وتعرض خيار الإصلاح).
- **الحروف العربية مقلوبة أو متقطعة (`ةعباتم`):**  
  يعني ذلك أن باتش `arabic_rtl.pchtxt` لم يُدمج بعد داخل نسخة اللعبة. افتح **Longshot Launcher** وتأكد من تفعيل `Arabic_OoT` ثم اضغط **Rebuild** مرة واحدة.
- **هل ملفات الحفظ (Saves) بأمان؟**  
  نعم، المثبّت يكتب فقط داخل `mods\Arabic_OoT\` (مع `language.txt` وتفعيل الإضافة في `mods.json`) ولا يمس مجلد الحفظ `LongshotLauncher-data\user\save` نهائياً.
- **هل يجب تعديل ملف `.nup`؟**  
  لا — احتفظ بملف `.nup` نظيفاً دائماً بدون تشغيل `Install.bat` الخاص بهشام عليه.

---

## الحقوق وإخلاء المسؤولية

- **التعريب العربي وإصلاح RTL:** **[هشام (Arabic Hesham)](https://arabichesham.com/games/the-legend-of-zelda-ocarina-of-time)** — الترجمة العربية والخطوط وملفات الواجهة وباتش الـ RTL.
- **منفذ Longshot ومشغّل الألعاب:** **MagicBeanDev** ومساهمو Longshot.
- **إخلاء المسؤولية:** هذا المستودع أداة تثبيت مستقلة بترخيص MIT، **ولا يستضيف أو يوزّع أي ملفات لعبة محمية بحقوق النشر أو ملفات تعريب مقرصنة**.

</div>
