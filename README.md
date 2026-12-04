# Ocarina of Time (Longshot PC Port) — Arabic Mod Installer

Clean, reversible installer for **Hesham's Arabic Localization** (`Arabic_Hesham_Zelda_OoT`) on **Longshot v3.2.0+** (The Legend of Zelda: Ocarina of Time — Switch 2 / PC Port).

> **Zero Copyrighted Files:** This repository and release archive contain **no** copyrighted game assets (`.zs`, `.nup`, or `main` binaries). Everything is installed directly from your own local `Arabic_Hesham_Zelda_OoT` download and your own Longshot game build.

> **IMPORTANT WARNING / تحذير مهم:**  
> Do **NOT** run `Arabic_Hesham_Zelda_OoT\Install.bat` on your `.nup` file! Always keep your `.nup` clean. If you already patched your `.nup`, run Hesham's `Uninstall.bat` first to restore it before building or playing in Longshot.  
> لا تشغّل ملف `Install.bat` الموجود داخل مجلد `Arabic_Hesham_Zelda_OoT` على ملف الـ `.nup` الخاص بك! احتفظ بملف `.nup` نظيفاً دائماً، وإذا قمت بتعديله مسبقاً شغّل `Uninstall.bat` الخاص بهشام أولاً لاستعادته.

---

## English Guide

### Prerequisites
- **Longshot v3.2.0+** built and working (via QuiverLauncher or standalone).
- Clean **Ocarina of Time Switch 2 `.nup` (v1.1.1)** used by Longshot.
- **Arabic_Hesham_Zelda_OoT** extracted locally (must contain `tools\patch.json` and `data\`).

### Quick Start (3 Steps)
1. **Launch the Installer:** Double-click **`Launch-GUI.bat`** (bilingual **العربية / English** interface).  
   - Confirm the auto-detected **Longshot Build** and **Arabic Patch** folders (or click **Browse...**).  
   - *(Tip: Keep your `.nup` clean — do NOT run Hesham's `Install.bat` on it.)*
2. **Install the Mod:** Click **Install Arabic Mod**.  
   - Copies and SHA-256 verifies all 8 RomFS localization files into `mods\Arabic_OoT\romfs\`.  
   - Dynamically extracts the ExeFS RTL hook into `mods\Arabic_OoT\exefs\arabic_rtl.pchtxt`.  
   - Optionally sets `language.txt` to `en-US` so the game loads `USen` texts.
3. **Rebuild Once:** Open **Longshot Launcher** and click **Rebuild** **once** so Longshot compiles `arabic_rtl.pchtxt` into the game build (`longshot.exe`), then launch and play!

### CLI / Batch Alternatives
- **Install:** Double-click **`Install.bat`** (or run `Install-Arabic-Longshot.ps1` in PowerShell), then click **Rebuild** once in Longshot Launcher.
- **Uninstall:** Double-click **`Uninstall.bat`** (or click **Uninstall** in the GUI) to remove `mods\Arabic_OoT\`, then click **Rebuild** once in Longshot Launcher to remove the ExeFS RTL patch from the game build.

### Troubleshooting FAQ
- **Game still shows English text:**  
  Longshot only loads `USen.Product.110.sarc.zs` when the game language is `en-US`. Check `language.txt` in your Longshot build folder (or enable the auto-fix checkbox in the GUI) so it is set to `en-US`.
- **Arabic letters are reversed or disconnected:**  
  The ExeFS RTL patch (`arabic_rtl.pchtxt`) has not been compiled into the game build yet. Open **Longshot Launcher** and click **Rebuild** once (making sure `Arabic_OoT` is enabled in the Mods tab).
- **Are my save files safe?**  
  Yes. This installer only writes inside `<LongshotBuild>\mods\Arabic_OoT\` (and optionally `language.txt`). Your saves in `LongshotLauncher-data\user\save` are never modified or deleted.

### How It Works
Longshot loads RomFS overrides from `<LongshotBuild>\mods\<ModName>\romfs\` and ExeFS patches (`.ips` / `.pchtxt`) from `<LongshotBuild>\mods\<ModName>\exefs\`, compiling active ExeFS patches ahead-of-time into `longshot.exe` when you click **Rebuild**. Rather than shipping a modified `main` binary, this installer reads your local `.longshot_exefs\main` and `Arabic_Hesham_Zelda_OoT\data\main` NSO0 `.text` segments, verifies matching `Module ID`s, and emits `arabic_rtl.pchtxt` containing only the 3-byte hook and RTL code-cave diff.

---

## الدليل العربي (Arabic Guide)

### المتطلبات
- وجود نسخة **Longshot v3.2.0+** مبنية وتعمل.
- ملف **`.nup` نظيف (v1.1.1)** للعبة Ocarina of Time Switch 2 بدون تعديل.
- فك ضغط مجلد التعريب **Arabic_Hesham_Zelda_OoT** محلياً (بحيث يحتوي على `tools\patch.json` ومجلد `data\`).

### البدء السريع في 3 خطوات
1. **تشغيل المثبّت:** شغّل **`Launch-GUI.bat`** (واجهة ثنائية اللغة **العربية / English**).  
   - تأكد من مجلد **Longshot** ومجلد **التعريب** المكتشفين تلقائياً (أو اخترهما عبر **تصفح...**).  
   - *(ملاحظة: احتفظ بملف `.nup` نظيفاً — لا تشغّل `Install.bat` الخاص بهشام عليه.)*
2. **تثبيت التعريب:** اضغط **تثبيت التعريب**.  
   - ينسخ ملفات التعريب الثمانية إلى `mods\Arabic_OoT\romfs\` ويتحقق من تطابق SHA-256.  
   - يستخرج باتش الـ RTL ديناميكياً إلى `mods\Arabic_OoT\exefs\arabic_rtl.pchtxt`.  
   - يضبط `language.txt` إلى `en-US` تلقائياً عند الحاجة.
3. **إعادة البناء مرة واحدة:** افتح **Longshot Launcher** واضغط **Rebuild** **مرة واحدة فقط** لدمج باتش الـ RTL في نسخة اللعبة (`longshot.exe`)، ثم شغّل اللعبة واستمتع!

### البديل النصي (سطر الأوامر)
- **التثبيت:** شغّل **`Install.bat`** (أو `Install-Arabic-Longshot.ps1`)، ثم اضغط **Rebuild** مرة واحدة في Longshot Launcher.
- **إزالة التثبيت:** شغّل **`Uninstall.bat`** (أو اضغط **إزالة التعريب** في الواجهة) لحذف `mods\Arabic_OoT\`، ثم اضغط **Rebuild** مرة واحدة في Longshot Launcher لإزالة باتش الـ RTL من نسخة اللعبة.

### الأسئلة الشائعة وحل المشاكل
- **اللعبة ما زالت تعرض النصوص بالإنجليزية:**  
  تأكد من أن ملف `language.txt` داخل مجلد نسخة Longshot مضبوط على `en-US` (تتوفر أداة ضبط تلقائي داخل الواجهة).
- **الحروف العربية مقلوبة أو متقطعة:**  
  يعني ذلك أن باتش الـ RTL (`arabic_rtl.pchtxt`) لم يُبنَ بعد داخل `longshot.exe`. افتح **Longshot Launcher** واضغط **Rebuild** مرة واحدة.
- **هل ملفات الحفظ (Saves) بأمان؟**  
  نعم، المثبّت يعمل فقط داخل `mods\Arabic_OoT\` ولا يمس مجلد الحفظ `LongshotLauncher-data\user\save` نهائياً.

---

## Credits & Disclaimer
- **Arabic Localization:** [Hesham](https://github.com) (`Arabic_Hesham_Zelda_OoT`) — Arabic translation, fonts, UI textures, and RTL ExeFS patch.
- **Longshot PC Port / Launcher:** MagicBeanDev and the Longshot contributors.
- **Disclaimer:** This tool is an independent, non-commercial mod installer utility. No Nintendo or copyrighted assets are included or distributed.
