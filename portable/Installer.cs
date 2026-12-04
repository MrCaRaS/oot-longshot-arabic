using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

internal static class Installer
{
    private static readonly UTF8Encoding Utf8 = new UTF8Encoding(false);
    private static readonly JavaScriptSerializer Json = new JavaScriptSerializer();
    private static ZipArchive payload;
    private static Manifest manifest;
    private static string build;
    private static string mod { get { return Path.Combine(build, "mods", "Arabic_OoT"); } }

    internal static bool IsEnglish { get; set; }
    private static string T(string ar, string en) { return IsEnglish ? en : ar; }

    public class Asset { public string path, patch, raw, originalTranslation; public string @base; public int level; public bool dictionary; }
    public class Manifest { public string dictionaryHash, baseMain; public int dictionaryStart, dictionaryLength; public Asset[] files; }
    public class BuildReceipt { public string sha1 { get; set; } }

    private static byte[] ReadEntry(string name)
    {
        using (Stream input = payload.GetEntry(name).Open())
        using (var memory = new MemoryStream()) { input.CopyTo(memory); return memory.ToArray(); }
    }
    private static string Hex(byte[] hash) { return BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant(); }
    private static string Hash(byte[] bytes) { using (var sha = SHA256.Create()) return Hex(sha.ComputeHash(bytes)); }
    private static string FileHash(string path)
    {
        using (var file = File.OpenRead(path))
        using (var sha = SHA256.Create()) return Hex(sha.ComputeHash(file));
    }
    private static string Fnv32Hex(byte[] data)
    {
        uint h = 0x811C9DC5u;
        foreach (byte b in data) h = (h ^ b) * 0x01000193u;
        return h.ToString("x8");
    }
    private static byte[] Slice(byte[] bytes, int offset, int count)
    {
        byte[] result = new byte[count];
        if (count != 0) Buffer.BlockCopy(bytes, offset, result, 0, count);
        return result;
    }

    internal static bool IsValidBuildFolder(string folder)
    {
        if (string.IsNullOrWhiteSpace(folder) || !Directory.Exists(folder)) return false;
        bool hasMain = File.Exists(Path.Combine(folder, ".longshot_exefs", "main"));
        bool hasExe = File.Exists(Path.Combine(folder, "bin", "longshot.exe")) || File.Exists(Path.Combine(folder, "longshot.exe"));
        return hasMain && hasExe;
    }

    internal static string GameExecutable(string folder)
    {
        if (string.IsNullOrWhiteSpace(folder)) return null;
        string binExe = Path.Combine(folder, "bin", "longshot.exe");
        if (File.Exists(binExe)) return binExe;
        string rootExe = Path.Combine(folder, "longshot.exe");
        return File.Exists(rootExe) ? rootExe : null;
    }

    internal static string FindLauncherExe(string folder)
    {
        if (string.IsNullOrWhiteSpace(folder)) return null;
        var cur = new DirectoryInfo(folder);
        for (int i = 0; i < 7 && cur != null; i++, cur = cur.Parent) {
            if (!cur.Exists) continue;
            string candidate = Path.Combine(cur.FullName, "LongshotLauncher.exe");
            if (File.Exists(candidate)) return candidate;
        }
        return null;
    }

    internal static string AutoDetectBuild()
    {
        var roots = new List<string>();
        foreach (string drive in new[] { "C", "D", "E", "F" }) {
            string drv = drive + ":\\";
            if (!Directory.Exists(drv)) continue;
            roots.Add(Path.Combine(drv, @"QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds"));
            roots.Add(Path.Combine(drv, @"Games\QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds"));
            try {
                foreach (string d in Directory.GetDirectories(drv, "Longshot*")) {
                    roots.Add(d);
                    roots.Add(Path.Combine(d, "builds"));
                    roots.Add(Path.Combine(d, @"LongshotLauncher-data\builds"));
                }
            } catch { }
        }
        string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        string appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        string profile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
        if (!string.IsNullOrEmpty(localApp))
            roots.Add(Path.Combine(localApp, @"QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds"));
        if (!string.IsNullOrEmpty(profile))
            roots.Add(Path.Combine(profile, @"Games\QuiverLauncher\data\apps\LongshotLauncher-LongshotLauncher\LongshotLauncher-data\builds"));
        foreach (string parent in new[] { localApp, appData, string.IsNullOrEmpty(profile) ? null : Path.Combine(profile, "Downloads") }) {
            if (string.IsNullOrEmpty(parent) || !Directory.Exists(parent)) continue;
            try {
                foreach (string d in Directory.GetDirectories(parent, "Longshot*")) {
                    roots.Add(d);
                    roots.Add(Path.Combine(d, "builds"));
                    roots.Add(Path.Combine(d, @"LongshotLauncher-data\builds"));
                }
            } catch { }
        }

        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var candidates = new List<DirectoryInfo>();
        Action<string> check = delegate(string p) {
            if (IsValidBuildFolder(p) && seen.Add(Path.GetFullPath(p)))
                candidates.Add(new DirectoryInfo(p));
        };

        foreach (string r in roots) {
            if (!Directory.Exists(r)) continue;
            check(r);
            try {
                foreach (string sub1 in Directory.GetDirectories(r)) {
                    check(sub1);
                    try {
                        foreach (string sub2 in Directory.GetDirectories(sub1))
                            check(sub2);
                    } catch { }
                }
            } catch { }
        }
        var best = candidates.OrderByDescending(d => d.LastWriteTimeUtc).FirstOrDefault();
        return best != null ? best.FullName : null;
    }

    private static byte[] Dictionary()
    {
        byte[] pack = File.ReadAllBytes(Path.Combine(build, "romfs/Pack/ZsDic.pack.zs"));
        if (Hash(pack) != manifest.dictionaryHash)
            throw new InvalidDataException(T(
                "قاموس اللعبة مختلف عن النسخة المدعومة. اختر نسخة مبنية من ملفات اللعبة الأصلية للتحديث 1.1.1.",
                "Game dictionary does not match supported v1.1.1 base files."));
        return Slice(Zstd.Unpack(pack, null), manifest.dictionaryStart, manifest.dictionaryLength);
    }

    private static byte[] Restore(byte[] source, byte[] delta)
    {
        using (var patch = new BinaryReader(new MemoryStream(delta))) {
            int length = patch.ReadInt32(), block = patch.ReadInt32(), sourceLength = patch.ReadInt32();
            if (sourceLength != source.Length || length <= 0 || block != 4 * 1024 * 1024)
                throw new InvalidDataException(T("تعذّرت قراءة بيانات التعريب. فكّ ضغط الحزمة مجددًا.", "Failed to read embedded delta payload."));
            byte[] target = new byte[length];
            for (int pos = 0; pos < length; pos += block) {
                int wanted = Math.Min(block, length - pos);
                int available = Math.Max(0, Math.Min(block, source.Length - pos));
                int stored = patch.ReadInt32();
                if (stored == 0) {
                    if (available != wanted)
                        throw new InvalidDataException(T("تختلف بيانات اللعبة عن النسخة المطلوبة للتعريب.", "Game data differs from expected v1.1.1 asset."));
                    Buffer.BlockCopy(source, pos, target, pos, wanted);
                } else {
                    byte[] frame = patch.ReadBytes(stored);
                    if (frame.Length != stored) throw new EndOfStreamException();
                    byte[] changed = Zstd.Unpack(frame, Slice(source, pos, available));
                    if (changed.Length != wanted)
                        throw new InvalidDataException(T("بيانات التعريب غير مكتملة. فكّ ضغط الحزمة مجددًا.", "Decompressed delta length mismatch."));
                    Buffer.BlockCopy(changed, 0, target, pos, wanted);
                }
            }
            if (patch.BaseStream.Position != patch.BaseStream.Length)
                throw new InvalidDataException(T("بيانات التعريب غير مطابقة للحزمة.", "Unexpected trailing bytes in delta payload."));
            return target;
        }
    }

    private static void StageAsset(string stage, Asset asset, byte[] dictionary)
    {
        byte[] bytes = File.ReadAllBytes(Path.Combine(build, "romfs", asset.path));
        if (Hash(bytes) != asset.@base)
            throw new InvalidDataException(T("يلزم الملف الأصلي من تحديث اللعبة 1.1.1 لاستكمال التثبيت: ", "Clean v1.1.1 base asset required for: ") + asset.path);
        byte[] dict = asset.dictionary ? dictionary : null;
        byte[] original = Zstd.Unpack(bytes, dict);
        byte[] translated = Restore(original, ReadEntry(asset.patch));
        if (Hash(translated) != asset.raw)
            throw new InvalidDataException(T("تعذّر تجهيز ملف التعريب ", "Failed preparing asset ") + asset.path);
        byte[] encoded = Zstd.Pack(translated, dict, asset.level);
        if (Hash(encoded) != asset.originalTranslation && Hash(Zstd.Unpack(encoded, dict)) != asset.raw)
            throw new InvalidDataException(T("تعذّر التحقق من ملف التعريب ", "Failed verifying encoded asset ") + asset.path);
        WriteStage(stage, "mods/Arabic_OoT/romfs/" + asset.path, encoded);
    }

    private static void WriteStage(string stage, string relative, byte[] bytes)
    {
        string path = Path.Combine(stage, relative);
        Directory.CreateDirectory(Path.GetDirectoryName(path));
        File.WriteAllBytes(path, bytes);
    }

    private static string[] LanguageLines()
    {
        string path = Path.Combine(build, "language.txt");
        return File.Exists(path) ? File.ReadAllLines(path) : new string[0];
    }

    private static bool LanguageCode(string line)
    {
        string s = line.Trim();
        return s.Length > 0 && !s.StartsWith("#") && !s.StartsWith("//");
    }

    private static void StageLanguage(string stage)
    {
        var lines = LanguageLines().ToList();
        int i = lines.FindIndex(LanguageCode);
        if (i < 0) lines.Add("en-US");
        else if (lines[i].Trim() == "en-US") return;
        else lines[i] = "en-US";
        WriteStage(stage, "language.txt", Utf8.GetBytes(String.Join(Environment.NewLine, lines) + Environment.NewLine));
    }

    private static void CheckDestination(string path)
    {
        for (string p = path; !String.Equals(p, build, StringComparison.OrdinalIgnoreCase); p = Path.GetDirectoryName(p)) {
            if (p == null) throw new IOException(T("مسار التثبيت خارج مجلد النسخة المحددة.", "Destination path escapes selected build folder."));
            if ((File.Exists(p) || Directory.Exists(p)) && (File.GetAttributes(p) & FileAttributes.ReparsePoint) != 0)
                throw new IOException(T("أحد مسارات التعديلات رابط إلى مجلد آخر:\n", "Mod/config path is a reparse point:\n") + p);
        }
    }

    private static void Commit(string stage, ref bool keepStage)
    {
        string[] pending = Directory.GetFiles(stage, "*", SearchOption.AllDirectories);
        var completed = new List<Tuple<string, string>>();
        try {
            foreach (string src in pending) {
                string dest = Path.Combine(build, src.Substring(stage.Length + 1));
                CheckDestination(dest);
                Directory.CreateDirectory(Path.GetDirectoryName(dest));
                string backup = null;
                if (File.Exists(dest)) {
                    backup = Path.Combine(stage, "restore-" + completed.Count);
                    File.Replace(src, dest, backup);
                } else File.Move(src, dest);
                completed.Add(Tuple.Create(dest, backup));
            }
        } catch {
            try {
                for (int i = completed.Count - 1; i >= 0; --i) {
                    var item = completed[i];
                    if (item.Item2 == null) File.Delete(item.Item1);
                    else File.Replace(item.Item2, item.Item1, null);
                }
            } catch (Exception restore) {
                keepStage = true;
                throw new IOException(T("تعذّر استرجاع بعض الملفات. ملفات الاستعادة هنا:\n", "Rollback failed; backup files remain at:\n") + stage, restore);
            }
            throw;
        }
    }

    private static List<string> ModsListCandidates()
    {
        var candidates = new List<string>();
        string options = Environment.GetEnvironmentVariable("HOS_OPTIONS_FILE");
        if (!String.IsNullOrEmpty(options)) {
            candidates.Add(Path.Combine(Path.GetDirectoryName(Path.GetFullPath(options)), "mods.json"));
        } else {
            string home = LauncherHome();
            if (home != null) candidates.Add(Path.Combine(home, "user", "mods.json"));
            string note = Path.Combine(build, "modcache", "mods_json.txt");
            if (File.Exists(note)) {
                string path = File.ReadLines(note).FirstOrDefault();
                if (!String.IsNullOrWhiteSpace(path) && Path.IsPathRooted(path.Trim())) candidates.Add(path.Trim());
            }
            candidates.Add(Path.Combine(build, "mods.json"));
        }
        return candidates;
    }

    private static string LauncherHome()
    {
        for (var dir = new DirectoryInfo(build); dir != null; dir = dir.Parent)
            if (File.Exists(Path.Combine(dir.FullName, "builds.json")) && Directory.Exists(Path.Combine(dir.FullName, "toolchains")))
                return dir.FullName;
        return null;
    }

    private static void EnableModInLists()
    {
        foreach (string listPath in ModsListCandidates().Distinct(StringComparer.OrdinalIgnoreCase)) {
            if (!File.Exists(listPath)) continue;
            try {
                var root = Json.DeserializeObject(File.ReadAllText(listPath, Utf8)) as Dictionary<string, object>;
                if (root == null || !root.ContainsKey("mods")) continue;
                var modsArr = root["mods"] as object[];
                if (modsArr == null) {
                    var al = root["mods"] as ArrayList;
                    if (al != null) modsArr = al.ToArray();
                }
                if (modsArr == null) continue;
                bool changed = false;
                foreach (object item in modsArr) {
                    var entry = item as Dictionary<string, object>;
                    if (entry == null) continue;
                    object idVal;
                    if (entry.TryGetValue("id", out idVal) && string.Equals(idVal as string, "local/Arabic_OoT", StringComparison.Ordinal)) {
                        object enVal;
                        if (entry.TryGetValue("enabled", out enVal) && enVal is bool && !(bool)enVal) {
                            entry["enabled"] = true;
                            changed = true;
                        }
                    }
                }
                if (changed) File.WriteAllText(listPath, Json.Serialize(root), Utf8);
            } catch { }
        }
        string oldList = Path.Combine(build, "longshot_mods.txt");
        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("HOS_OPTIONS_FILE")) && File.Exists(oldList)) {
            try {
                var lines = File.ReadAllLines(oldList, Utf8);
                bool changed = false;
                for (int i = 0; i < lines.Length; i++) {
                    if (lines[i] == "off Arabic_OoT") {
                        lines[i] = "on Arabic_OoT";
                        changed = true;
                    }
                }
                if (changed) File.WriteAllLines(oldList, lines, Utf8);
            } catch { }
        }
    }

    private static bool Disabled()
    {
        string list = ModsListCandidates().FirstOrDefault(File.Exists);
        if (list != null) {
            try {
                var root = Json.DeserializeObject(File.ReadAllText(list, Utf8)) as Dictionary<string, object>;
                if (root != null && root.ContainsKey("mods")) {
                    var modsList = root["mods"] as IEnumerable;
                    if (modsList != null) {
                        foreach (object item in modsList) {
                            var entry = item as Dictionary<string, object>;
                            if (entry == null) continue;
                            object idVal, enVal;
                            if (entry.TryGetValue("id", out idVal) && string.Equals(idVal as string, "local/Arabic_OoT", StringComparison.Ordinal)) {
                                return entry.TryGetValue("enabled", out enVal) && enVal is bool && !(bool)enVal;
                            }
                        }
                    }
                }
            } catch { }
            return false;
        }
        string old = Path.Combine(build, "longshot_mods.txt");
        return String.IsNullOrEmpty(Environment.GetEnvironmentVariable("HOS_OPTIONS_FILE")) && File.Exists(old) && File.ReadLines(old).FirstOrDefault(
            line => line == "off Arabic_OoT" || line == "on Arabic_OoT") == "off Arabic_OoT";
    }

    private static void Install(byte[] dict, Action<int, string> progress)
    {
        if (Process.GetProcessesByName("longshot").Length != 0)
            throw new IOException(T("أغلق اللعبة أولًا، ثم اضغط «تثبيت التعريب» مرة أخرى.", "Close longshot.exe first, then click Install again."));
        string stage = Path.Combine(build, ".arabic-install-" + Guid.NewGuid().ToString("N"));
        Directory.CreateDirectory(stage);
        bool keep = false;
        try {
            for (int i = 0; i < manifest.files.Length; i++) {
                progress(8 + i * 9, T(
                    String.Format("جارٍ تجهيز ملف التعريب {0} من {1}…", i + 1, manifest.files.Length),
                    String.Format("Preparing Arabic asset {0} of {1}…", i + 1, manifest.files.Length)));
                StageAsset(stage, manifest.files[i], dict);
            }
            WriteStage(stage, "mods/Arabic_OoT/exefs/arabic_rtl.pchtxt", ReadEntry("arabic_rtl.pchtxt"));
            StageLanguage(stage);
            Commit(stage, ref keep);
            EnableModInLists();
        } finally { if (!keep && Directory.Exists(stage)) Directory.Delete(stage, true); }
    }

    private static bool ImageMatches(byte[] patch)
    {
        string imgPath = Path.Combine(build, "image.bin");
        if (!File.Exists(imgPath)) return false;
        // rtld occupies the first 0x20000 bytes in Longshot's image.bin.
        using (var img = new FileStream(imgPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
            foreach (string line in Utf8.GetString(patch).Split('\n')) {
                if (!Regex.IsMatch(line, "^[0-9a-f]{8} ")) continue;
                string[] pair = line.Trim().Split(' ');
                img.Position = 0x20000 + Convert.ToInt64(pair[0], 16);
                for (int i = 0; i < pair[1].Length; i += 2)
                    if (img.ReadByte() != Convert.ToByte(pair[1].Substring(i, 2), 16)) return false;
            }
        }
        return true;
    }

    private static bool BinaryMatchesReceipt()
    {
        string path = Path.Combine(build, ".longshot_installed.json");
        if (!File.Exists(path)) return true;
        var entries = Json.Deserialize<Dictionary<string, BuildReceipt>>(File.ReadAllText(path));
        foreach (string name in new[] { "bin/longshot.exe", "image.bin" }) {
            BuildReceipt entry;
            if (!entries.TryGetValue(name, out entry) || entry == null || String.IsNullOrEmpty(entry.sha1)) continue;
            string target = Path.Combine(build, name);
            if (!File.Exists(target)) return false;
            using (var input = new FileStream(target, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
            using (var hash = SHA1.Create())
                if (!String.Equals(Hex(hash.ComputeHash(input)), entry.sha1, StringComparison.OrdinalIgnoreCase)) return false;
        }
        return true;
    }

    private static bool ExefsPatchRecorded(byte[] rtl)
    {
        string record = Path.Combine(build, "exefs_patches.txt");
        if (!File.Exists(record)) return false;
        string fnv = Regex.Escape(Fnv32Hex(rtl));
        string pattern = @"^Arabic_OoT\tarabic_rtl\.pchtxt\t" + fnv + @"\tcode(?:\t|$)";
        return File.ReadLines(record).Any(line => Regex.IsMatch(line, pattern, RegexOptions.IgnoreCase));
    }

    private static int Verify(byte[] dict, out string result)
    {
        foreach (Asset asset in manifest.files) {
            string path = Path.Combine(mod, "romfs", asset.path);
            if (!File.Exists(path) || (FileHash(path) != asset.originalTranslation &&
                Hash(Zstd.Unpack(File.ReadAllBytes(path), asset.dictionary ? dict : null)) != asset.raw))
                throw new InvalidDataException(T("اضغط «تثبيت التعريب» لإصلاح الملف ", "Click Install to repair missing/mismatched file: ") + asset.path);
        }
        byte[] rtl = ReadEntry("arabic_rtl.pchtxt");
        string patch = Path.Combine(mod, "exefs/arabic_rtl.pchtxt");
        if (!File.Exists(patch) || FileHash(patch) != Hash(rtl))
            throw new InvalidDataException(T("ملف تصحيح اتجاه النص مفقود أو تغيّر. اضغط «تثبيت التعريب» لاستعادته.", "RTL patch file is missing or modified. Click Install to restore it."));
        if ((LanguageLines().FirstOrDefault(LanguageCode) ?? "").Trim() != "en-US")
            throw new InvalidDataException(T("اضغط «تثبيت التعريب» لضبط لغة اللعبة على en-US.", "Click Install to set language.txt to en-US."));
        if (Disabled()) {
            result = T("التعريب مثبّت لكنه معطّل في قائمة التعديلات (mods.json).", "Arabic mod is installed but disabled in mods.json.");
            return 2;
        }
        bool applied = ExefsPatchRecorded(rtl);
        if (!applied || !ImageMatches(rtl)) {
            result = T(
                "تم تثبيت ملفات التعريب. تحتاج النسخة إلى إعادة البناء (Rebuild) مرة واحدة في Longshot Launcher لتطبيق تصحيح اتجاه النص.",
                "Arabic mod files installed. Click Rebuild once in Longshot Launcher to apply the RTL ExeFS patch.");
            return 2;
        }
        if (!BinaryMatchesReceipt()) {
            result = T("ملفات التشغيل تختلف عمّا سجّله Longshot عند البناء.", "Game binaries differ from Longshot's build receipt.");
            return 2;
        }
        result = T("تم التحقق من ملفات التعريب الثمانية وتصحيح اتجاه النص. يمكنك تشغيل اللعبة الآن!",
                   "All 8 Arabic assets and RTL ExeFS patch verified. Ready to play!");
        return 0;
    }

    internal static int ProbeQuick(string selected, out string message)
    {
        build = BuildFolder(selected);
        using (payload = new ZipArchive(Assembly.GetExecutingAssembly().GetManifestResourceStream("translation"))) {
            manifest = Json.Deserialize<Manifest>(Utf8.GetString(ReadEntry("manifest.json")));
            if (!Directory.Exists(mod)) {
                message = T("التعريب غير مثبّت بعد في هذه النسخة. اضغط «تثبيت التعريب» للبدء.",
                            "Arabic mod is not installed yet in this build. Click Install to begin.");
                return 1;
            }
            foreach (Asset asset in manifest.files) {
                string path = Path.Combine(mod, "romfs", asset.path);
                if (!File.Exists(path)) {
                    message = T("بعض ملفات التعريب غير مكتملة. اضغط «تثبيت التعريب» لإصلاحها.",
                                "Some Arabic mod files are missing. Click Install to repair.");
                    return 1;
                }
            }
            byte[] rtl = ReadEntry("arabic_rtl.pchtxt");
            string patch = Path.Combine(mod, "exefs/arabic_rtl.pchtxt");
            if (!File.Exists(patch) || FileHash(patch) != Hash(rtl) || (LanguageLines().FirstOrDefault(LanguageCode) ?? "").Trim() != "en-US") {
                message = T("ملف RTL أو language.txt يحتاج إلى ضبط. اضغط «تثبيت التعريب».",
                            "RTL patch or language.txt needs update. Click Install.");
                return 1;
            }
            if (Disabled() || !ExefsPatchRecorded(rtl) || !ImageMatches(rtl) || !BinaryMatchesReceipt()) {
                message = T("ملفات التعريب مثبّتة، وبقيت خطوة إعادة البناء (Rebuild) في Longshot Launcher.",
                            "Arabic files are installed — Rebuild once in Longshot Launcher to activate RTL.");
                return 2;
            }
            message = T("التعريب مثبّت وباتش RTL مفعّل — جاهز للعب!",
                        "Arabic mod installed & RTL active — ready to play!");
            return 0;
        }
    }

    internal static string BuildFolder(string selected)
    {
        string folder = Path.GetFullPath(selected).TrimEnd(Path.DirectorySeparatorChar);
        if (!File.Exists(folder)) return folder;
        if (!String.Equals(Path.GetFileName(folder), "longshot.exe", StringComparison.OrdinalIgnoreCase))
            throw new InvalidDataException(T("اختر ملف تشغيل اللعبة longshot.exe.", "Select longshot.exe from your Longshot build."));
        folder = Path.GetDirectoryName(folder);
        return String.Equals(Path.GetFileName(folder), "bin", StringComparison.OrdinalIgnoreCase)
            ? Path.GetDirectoryName(folder) : folder;
    }

    internal static int Run(string selected, bool verify, Action<int, string> progress, out string result)
    {
        build = BuildFolder(selected);
        progress(2, T("جارٍ التحقق من نسخة اللعبة المحددة…", "Checking selected Longshot build…"));
        using (payload = new ZipArchive(Assembly.GetExecutingAssembly().GetManifestResourceStream("translation"))) {
            manifest = Json.Deserialize<Manifest>(Utf8.GetString(ReadEntry("manifest.json")));
            string exePath = GameExecutable(build);
            if (exePath == null || !File.Exists(Path.Combine(build, ".longshot_exefs/main")) ||
                FileHash(Path.Combine(build, ".longshot_exefs/main")) != manifest.baseMain)
                throw new InvalidDataException(T(
                    "اختر ملف longshot.exe من نسخة Longshot المبنية من تحديث اللعبة 1.1.1.",
                    "Select a valid Longshot build (v1.1.1) containing .longshot_exefs/main and longshot.exe."));
            string overrideMods = Environment.GetEnvironmentVariable("HOS_MODS");
            if (!String.IsNullOrWhiteSpace(overrideMods) && !String.Equals(Path.GetFullPath(overrideMods).TrimEnd('\\'), Path.Combine(build, "mods"), StringComparison.OrdinalIgnoreCase))
                throw new IOException(T(
                    "إعداد HOS_MODS يوجّه اللعبة إلى مجلد تعديلات مختلف.",
                    "HOS_MODS points to a different mods folder than the selected build."));
            using (var guard = new System.Threading.Mutex(false, "Local\\LongshotArabic-" + Hash(Utf8.GetBytes(build.ToUpperInvariant())))) {
                bool locked;
                try { locked = guard.WaitOne(0); } catch (System.Threading.AbandonedMutexException) { locked = true; }
                if (!locked) throw new IOException(T("يجري تثبيت أو فحص آخر لهذه النسخة. انتظر حتى يكتمل.", "Another install/verify operation is running on this build."));
                try {
                    byte[] dict = Dictionary();
                    if (!verify) Install(dict, progress);
                    progress(verify ? 10 : 85, T("جارٍ فحص ملفات التعريب واتجاه النص…", "Verifying Arabic assets and RTL status…"));
                    return Verify(dict, out result);
                } finally { guard.ReleaseMutex(); }
            }
        }
    }

    internal static int Uninstall(string selected, out string result)
    {
        build = BuildFolder(selected);
        if (Process.GetProcessesByName("longshot").Length != 0)
            throw new IOException(T("أغلق اللعبة (longshot.exe) أولًا قبل إزالة التعريب.", "Close longshot.exe before uninstalling."));
        if (Directory.Exists(mod)) {
            CheckDestination(mod);
            Directory.Delete(mod, true);
            result = T("تمت إزالة مجلد التعريب (mods\\Arabic_OoT). اضغط Rebuild مرة واحدة في Longshot Launcher لإزالة تصحيح RTL من نسخة اللعبة.",
                       "Removed mods\\Arabic_OoT. Click Rebuild once in Longshot Launcher to revert the RTL ExeFS patch from the game build.");
        } else {
            result = T("مجلد التعريب غير موجود (مُزال مسبقاً).", "Arabic mod folder not found (already uninstalled).");
        }
        return 0;
    }

    internal static string ErrorText(Exception error)
    {
        if (error is DllNotFoundException || error is BadImageFormatException)
            return T("فكّ ضغط جميع محتويات الحزمة في مجلد واحد، وتأكد من وجود libzstd.dll بجوار المثبّت.",
                     "Extract all archive contents together and keep libzstd.dll next to Arabic Installer.exe.");
        if (error is FileNotFoundException || error is DirectoryNotFoundException)
            return T("تعذّر العثور على ملف مطلوب:\n", "Required file not found:\n") +
                ((error is FileNotFoundException) ? ((FileNotFoundException)error).FileName : error.Message);
        if (error is UnauthorizedAccessException)
            return T("تعذّر الوصول إلى مجلد النسخة. تحقّق من صلاحيات الكتابة.", "Access denied writing to build folder.");
        if (error is OutOfMemoryException)
            return T("الذاكرة المتاحة غير كافية. أغلق البرامج الأخرى وأعد المحاولة.", "Insufficient memory. Close other programs and retry.");
        if (Regex.IsMatch(error.Message, @"[\u0600-\u06ff]") && !IsEnglish) return error.Message;
        return error.Message;
    }

    [STAThread] private static int Main(string[] args)
    {
        try {
            if (Console.IsOutputRedirected)
                Console.SetOut(new StreamWriter(Console.OpenStandardOutput(), Utf8) { AutoFlush = true });
        } catch { }
        if (args.Length == 1 && args[0] == "--dry-run") {
            return ArabicWindow.DryRun();
        }
        bool gui = args.Length < 2;
        try {
            bool verify = args.Length > 0 && args[0] == "--verify";
            bool uninstall = args.Length > 0 && args[0] == "--uninstall";
            if (args.Length > 2 || (args.Length > 0 && !verify && !uninstall && args[0] != "--install"))
                throw new ArgumentException("Usage: --install <dir> | --verify <dir> | --uninstall <dir> | --dry-run");
            if (gui) return ArabicWindow.Show(verify);
            string result;
            int status = uninstall
                ? Uninstall(args[1], out result)
                : Run(args[1], verify, delegate(int percent, string text) { Console.WriteLine(text); }, out result);
            Console.WriteLine(result);
            return status;
        } catch (Exception error) {
            string detail = ErrorText(error);
            if (gui) System.Windows.MessageBox.Show(detail, "Ocarina of Time — Arabic Installer");
            else Console.Error.WriteLine(detail);
            return 1;
        }
    }
}

internal static class Zstd
{
    private const string Library = "libzstd.dll";
    [DllImport(Library)] private static extern ulong ZSTD_getFrameContentSize(byte[] src, ulong size);
    [DllImport(Library)] private static extern ulong ZSTD_compressBound(ulong size);
    [DllImport(Library)] private static extern uint ZSTD_isError(ulong result);
    [DllImport(Library)] private static extern IntPtr ZSTD_getErrorName(ulong result);
    [DllImport(Library)] private static extern IntPtr ZSTD_createDCtx();
    [DllImport(Library)] private static extern IntPtr ZSTD_createCCtx();
    [DllImport(Library)] private static extern ulong ZSTD_freeDCtx(IntPtr ctx);
    [DllImport(Library)] private static extern ulong ZSTD_freeCCtx(IntPtr ctx);
    [DllImport(Library)] private static extern ulong ZSTD_decompress_usingDict(IntPtr ctx, [Out] byte[] dst, ulong cap, byte[] src, ulong len, byte[] dict, ulong ds);
    [DllImport(Library)] private static extern ulong ZSTD_compress_usingDict(IntPtr ctx, [Out] byte[] dst, ulong cap, byte[] src, ulong len, byte[] dict, ulong ds, int level);
    private static int Checked(ulong result)
    {
        if (ZSTD_isError(result) != 0) throw new InvalidDataException(Marshal.PtrToStringAnsi(ZSTD_getErrorName(result)));
        return checked((int)result);
    }
    internal static byte[] Unpack(byte[] src, byte[] dict)
    {
        ulong len = (ulong)src.Length;
        ulong size = ZSTD_getFrameContentSize(src, len);
        if (size > 300 * 1024 * 1024) throw new InvalidDataException("Unexpected compressed frame size.");
        byte[] result = new byte[(int)size];
        IntPtr ctx = ZSTD_createDCtx();
        if (ctx == IntPtr.Zero) throw new OutOfMemoryException();
        try {
            if (Checked(ZSTD_decompress_usingDict(ctx, result, size, src, len, dict, (ulong)(dict == null ? 0 : dict.Length))) != result.Length)
                throw new InvalidDataException("Decompressed size mismatch.");
            return result;
        } finally { ZSTD_freeDCtx(ctx); }
    }
    internal static byte[] Pack(byte[] src, byte[] dict, int level)
    {
        ulong len = (ulong)src.Length, cap = ZSTD_compressBound(len);
        byte[] result = new byte[checked((int)cap)];
        IntPtr ctx = ZSTD_createCCtx();
        if (ctx == IntPtr.Zero) throw new OutOfMemoryException();
        try {
            int size = Checked(ZSTD_compress_usingDict(ctx, result, cap, src, len, dict, (ulong)(dict == null ? 0 : dict.Length), level));
            Array.Resize(ref result, size);
            return result;
        } finally { ZSTD_freeCCtx(ctx); }
    }
}
