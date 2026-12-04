دليل تعريب أوكارينا أوف تايم (النسخة المستقلة v1.3.0)
Ocarina of Time Arabic Localization — Standalone Portable Installer v1.3.0
تعريب هشام • ويندوز 64 بت • Longshot 3.2.0+ • تحديث اللعبة 1.1.1

====================================================================
[العربية]
====================================================================
البدء السريع (خطوتان فقط):
١. انقر بزر الفأرة الأيمن على ملف ZIP واختر «استخراج الكل»، وافتح المجلد الناتج.
   (مهم: اترك ملف libzstd.dll بجوار Arabic Installer.exe ولا تغيّر ملف .nup الأصلي!)
٢. أغلق اللعبة وشغّل Arabic Installer.exe.
   - سيكتشف المثبّت نسخة Longshot تلقائياً (أو اضغط «اختيار ملف اللعبة» واختر longshot.exe).
   - اضغط «تثبيت التعريب»؛ سيقوم المثبّت بتجهيز الملفات الثمانية وضبط language.txt على en-US وتفعيل Arabic_OoT تلقائياً.
٣. إذا ظهرت بطاقة «إعادة البناء (Rebuild)»:
   - تحذير: إذا شغّلت اللعبة قبل Rebuild، ستظهر الحروف العربية مقلوبة ومنفصلة (ةعباتم)!
   - اضغط «فتح Longshot Launcher» من داخل المثبّت، واختر نسختك واضغط Rebuild مرة واحدة فقط.
   - سيكتشف المثبّت اكتمال البناء تلقائياً ويُظهر زر «تشغيل اللعبة» باللون الأخضر!

إزالة التعريب:
- أغلق اللعبة، افتح Arabic Installer.exe واضغط «إزالة التعريب»، ثم اضغط Rebuild مرة واحدة في Longshot Launcher.

====================================================================
[English]
====================================================================
Quick Start (2 Steps):
1. Extract the entire ZIP into one folder (keep libzstd.dll next to Arabic Installer.exe).
   Important: Keep your base .nup clean — do NOT run Hesham's Install.bat on it.
2. Close the game and run Arabic Installer.exe.
   - It auto-detects your Longshot build (or click Browse to pick longshot.exe).
   - Click "Install Arabic Mod" (automatically installs/verifies files, sets en-US, and enables Arabic_OoT).
3. If the "Rebuild Required" card appears:
   - Warning: Launching before Rebuild causes reversed/disconnected Arabic letters (ةعباتم)!
   - Click "Open Longshot Launcher", select your build, and click Rebuild once.
   - The installer watches for completion automatically and turns green with a "Play Game" button!

Command-Line Usage:
  "Arabic Installer.exe" --install "D:\Games\Longshot"
  "Arabic Installer.exe" --verify "D:\Games\Longshot"
  "Arabic Installer.exe" --uninstall "D:\Games\Longshot"
  "Arabic Installer.exe" --dry-run

Credits:
- Arabic translation, fonts, UI textures, and RTL patch by Hesham.
- Longshot PC Port by MagicBeanDev. Zstandard license in Zstandard-LICENSE.txt.
