using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;

internal sealed class ArabicWindow
{
    private readonly Window window;
    private readonly Button browse, install, verify, uninstall, langToggle, openLauncher, playGame;
    private readonly TextBlock titleBlock, subtitleBlock, step1Title, step1Desc, step2Title, step2Desc;
    private readonly TextBlock buildBadgeText, state, detail, rebuildTitle, rebuildWarn, rebuildStepsText, watcherBadge;
    private readonly Border buildBadge, rebuildPanel;
    private readonly TextBox pathBox;
    private readonly ProgressBar progress;
    private readonly DispatcherTimer rebuildWatcher;
    private readonly List<object> resolvedControls = new List<object>();

    private string selected;
    private string launcherExe;
    private bool busy;
    private bool autoDetected;
    private int exitCode = 1;

    private T FindRequired<T>(string name) where T : class
    {
        var ctrl = window.FindName(name) as T;
        if (ctrl == null) throw new InvalidOperationException("Missing XAML control: " + name);
        resolvedControls.Add(ctrl);
        return ctrl;
    }

    internal ArabicWindow(bool verifyMode)
    {
        using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("window.xaml"))
            window = (Window)XamlReader.Load(stream);
        window.Width = Math.Min(window.Width, SystemParameters.WorkArea.Width);
        window.Height = Math.Min(window.Height, SystemParameters.WorkArea.Height);

        titleBlock = FindRequired<TextBlock>("TitleBlock");
        subtitleBlock = FindRequired<TextBlock>("SubtitleBlock");
        langToggle = FindRequired<Button>("LangToggle");
        step1Title = FindRequired<TextBlock>("Step1Title");
        step1Desc = FindRequired<TextBlock>("Step1Desc");
        buildBadge = FindRequired<Border>("BuildBadge");
        buildBadgeText = FindRequired<TextBlock>("BuildBadgeText");
        browse = FindRequired<Button>("Browse");
        pathBox = FindRequired<TextBox>("PathBox");
        step2Title = FindRequired<TextBlock>("Step2Title");
        step2Desc = FindRequired<TextBlock>("Step2Desc");
        install = FindRequired<Button>("Install");
        verify = FindRequired<Button>("Verify");
        uninstall = FindRequired<Button>("Uninstall");
        rebuildPanel = FindRequired<Border>("RebuildPanel");
        rebuildTitle = FindRequired<TextBlock>("RebuildTitle");
        rebuildWarn = FindRequired<TextBlock>("RebuildWarn");
        rebuildStepsText = FindRequired<TextBlock>("RebuildStepsText");
        openLauncher = FindRequired<Button>("OpenLauncher");
        watcherBadge = FindRequired<TextBlock>("WatcherBadge");
        state = FindRequired<TextBlock>("State");
        playGame = FindRequired<Button>("PlayGame");
        detail = FindRequired<TextBlock>("Detail");
        progress = FindRequired<ProgressBar>("Progress");

        rebuildWatcher = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        rebuildWatcher.Tick += OnRebuildWatcherTick;

        langToggle.Click += delegate {
            Installer.IsEnglish = !Installer.IsEnglish;
            ApplyLanguage();
            if (selected != null && !busy) RefreshQuickState();
        };

        browse.Click += delegate {
            var picker = new OpenFileDialog {
                Title = Installer.IsEnglish ? "Select longshot.exe from your build" : "اختر ملف تشغيل نسختك من اللعبة",
                Filter = "Longshot (longshot.exe)|longshot.exe",
                CheckFileExists = true
            };
            if (picker.ShowDialog(window) == true) {
                autoDetected = false;
                SelectBuild(picker.FileName);
            }
        };

        install.Click += delegate { RunAction(false, false); };
        verify.Click += delegate { RunAction(true, false); };
        uninstall.Click += delegate { RunAction(false, true); };

        openLauncher.Click += delegate {
            if (!string.IsNullOrEmpty(launcherExe) && File.Exists(launcherExe))
                Process.Start(new ProcessStartInfo(launcherExe) { UseShellExecute = true });
        };

        playGame.Click += delegate {
            string exe = Installer.GameExecutable(selected);
            if (!string.IsNullOrEmpty(exe) && File.Exists(exe))
                Process.Start(new ProcessStartInfo(exe) { WorkingDirectory = Path.GetDirectoryName(exe), UseShellExecute = true });
        };

        window.Closing += delegate(object sender, System.ComponentModel.CancelEventArgs e) {
            if (busy) {
                e.Cancel = true;
                state.Text = Installer.IsEnglish ? "Wait for the current operation to finish" : "انتظر اكتمال العملية قبل إغلاق النافذة";
                return;
            }
            rebuildWatcher.Stop();
        };

        ApplyLanguage();

        string detected = Installer.AutoDetectBuild();
        if (!string.IsNullOrEmpty(detected)) {
            autoDetected = true;
            SelectBuild(detected);
        } else if (verifyMode) {
            state.Text = Installer.IsEnglish ? "Verify Installed Translation" : "فحص التعريب المثبّت";
            detail.Text = Installer.IsEnglish ? "Select longshot.exe, then click Verify." : "اختر ملف تشغيل نسختك، ثم اضغط «فحص التعريب» للتحقق من الملفات واتجاه النص.";
        }
    }

    private void ApplyLanguage()
    {
        bool en = Installer.IsEnglish;
        window.FlowDirection = en ? FlowDirection.LeftToRight : FlowDirection.RightToLeft;
        window.Title = en ? "Ocarina of Time — Arabic Mod Installer" : "مثبّت تعريب أوكارينا أوف تايم";
        titleBlock.Text = en ? "Ocarina of Time — Arabic Mod" : "تعريب أوكارينا أوف تايم";
        subtitleBlock.Text = en ? "Hesham Arabic Localization for Longshot (Windows) • Game Update 1.1.1" : "تعريب هشام لنسخة Longshot على ويندوز • تحديث اللعبة 1.1.1";
        langToggle.Content = en ? "العربية" : "English";

        step1Title.Text = en ? "1. Game Build Folder" : "١. نسخة اللعبة";
        step1Desc.Text = en
            ? "Close the game first. Auto-detects your Longshot build, or browse for longshot.exe."
            : "أغلق اللعبة. يكتشف المثبّت نسختك تلقائياً، أو اضغط لاختيار longshot.exe يدوياً.";
        browse.Content = en ? "Browse..." : "اختيار ملف اللعبة";

        step2Title.Text = en ? "2. Install & Verify" : "٢. التثبيت والفحص";
        step2Desc.Text = en
            ? "Includes Arabic texts, fonts, UI, and RTL fix. Automatically sets en-US and enables Arabic_OoT."
            : "تشمل الحزمة النصوص والخطوط والواجهة وتصحيح اتجاه الكتابة، وتضبط en-US وتفعّل Arabic_OoT تلقائياً.";
        install.Content = en ? "Install Arabic Mod" : "تثبيت التعريب";
        verify.Content = en ? "Verify" : "فحص التعريب";
        uninstall.Content = en ? "Uninstall" : "إزالة التعريب";

        rebuildTitle.Text = en ? "Final Step: Rebuild Required" : "الخطوة الأخيرة: إعادة البناء (Rebuild)";
        rebuildWarn.Text = en
            ? "Warning: If you launch before Rebuild, Arabic letters will appear reversed (ةعباتم)!"
            : "تحذير: إذا شغّلت اللعبة قبل الضغط على Rebuild، ستظهر الحروف العربية مقلوبة ومنفصلة (ةعباتم)!";
        rebuildStepsText.Text = en
            ? "1. Click \"Open Longshot Launcher\" below.\n2. Select your build and click Rebuild once."
            : "١. اضغط «فتح Longshot Launcher» بالأسفل.\n٢. اختر نسختك واضغط Rebuild مرة واحدة فقط.";
        openLauncher.Content = en ? "Open Longshot Launcher" : "فتح Longshot Launcher";
        watcherBadge.Text = en ? "Watching for Rebuild completion..." : "بانتظار اكتمال البناء تلقائياً...";
        playGame.Content = en ? "Play Game" : "تشغيل اللعبة";

        if (selected == null) {
            buildBadgeText.Text = en ? "Not selected" : "غير محدد";
            state.Text = en ? "Waiting for game build" : "بانتظار اختيار اللعبة";
            detail.Text = en ? "Click Browse to select longshot.exe from your build." : "اضغط «اختيار ملف اللعبة» للبدء. إذا سبق أن ثبّتَّ التعريب، يمكنك فحصه مباشرة.";
        } else {
            buildBadgeText.Text = autoDetected
                ? (en ? "Auto-detected" : "تم الاكتشاف تلقائياً")
                : (en ? "Valid build" : "نسخة صالحة");
        }
    }

    private void SelectBuild(string fileOrDir)
    {
        rebuildWatcher.Stop();
        selected = Installer.BuildFolder(fileOrDir);
        pathBox.Text = selected;
        pathBox.ToolTip = selected;
        pathBox.ScrollToEnd();
        browse.IsEnabled = install.IsEnabled = verify.IsEnabled = uninstall.IsEnabled = true;
        progress.Visibility = Visibility.Collapsed;

        buildBadge.Background = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#1A3624"));
        buildBadgeText.Foreground = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#3FB950"));
        buildBadgeText.Text = autoDetected
            ? (Installer.IsEnglish ? "Auto-detected" : "تم الاكتشاف تلقائياً")
            : (Installer.IsEnglish ? "Valid build" : "نسخة صالحة");

        launcherExe = Installer.FindLauncherExe(selected);
        openLauncher.IsEnabled = !string.IsNullOrEmpty(launcherExe);
        RefreshQuickState();
    }

    private void RefreshQuickState()
    {
        try {
            string msg;
            int status = Installer.ProbeQuick(selected, out msg);
            ApplyStatusUi(status, msg);
        } catch {
            rebuildPanel.Visibility = Visibility.Collapsed;
            playGame.Visibility = Visibility.Collapsed;
        }
    }

    private void ApplyStatusUi(int status, string msg)
    {
        exitCode = status;
        bool en = Installer.IsEnglish;
        if (status == 0) {
            rebuildWatcher.Stop();
            rebuildPanel.Visibility = Visibility.Collapsed;
            playGame.Visibility = Visibility.Visible;
            state.Foreground = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#3FB950"));
            state.Text = en ? "RTL Active — Ready to Play!" : "التعريب جاهز للعب!";
        } else if (status == 2) {
            playGame.Visibility = Visibility.Collapsed;
            rebuildPanel.Visibility = Visibility.Visible;
            state.Foreground = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#F0B429"));
            state.Text = en ? "Rebuild Required" : "بقيت إعادة البناء";
            if (!rebuildWatcher.IsEnabled) rebuildWatcher.Start();
        } else {
            rebuildWatcher.Stop();
            rebuildPanel.Visibility = Visibility.Collapsed;
            playGame.Visibility = Visibility.Collapsed;
            state.Foreground = Brushes.Wheat;
            state.Text = en ? "Ready to Install" : "جاهز للتثبيت";
        }
        detail.Text = msg;
    }

    private void OnRebuildWatcherTick(object sender, EventArgs e)
    {
        if (busy || string.IsNullOrEmpty(selected)) return;
        try {
            string msg;
            if (Installer.ProbeQuick(selected, out msg) == 0) {
                rebuildWatcher.Stop();
                RunAction(true, false);
            }
        } catch { }
    }

    private async void RunAction(bool checkOnly, bool uninstallMode)
    {
        if (busy || selected == null) return;
        busy = true;
        rebuildWatcher.Stop();
        browse.IsEnabled = install.IsEnabled = verify.IsEnabled = uninstall.IsEnabled = false;
        progress.Visibility = Visibility.Visible;
        progress.Value = uninstallMode ? 40 : 0;
        state.Foreground = Brushes.Wheat;
        state.Text = uninstallMode
            ? (Installer.IsEnglish ? "Uninstalling..." : "جارٍ إزالة التعريب")
            : (checkOnly ? (Installer.IsEnglish ? "Verifying..." : "جارٍ فحص التعريب")
                         : (Installer.IsEnglish ? "Installing..." : "جارٍ تثبيت التعريب"));

        try {
            string message = null;
            int status = await Task.Run(delegate {
                if (uninstallMode) return Installer.Uninstall(selected, out message);
                return Installer.Run(selected, checkOnly, delegate(int percent, string text) {
                    window.Dispatcher.Invoke(new Action(delegate { progress.Value = percent; detail.Text = text; }));
                }, out message);
            });
            progress.Value = 100;
            if (uninstallMode) {
                exitCode = 0;
                rebuildPanel.Visibility = Visibility.Collapsed;
                playGame.Visibility = Visibility.Collapsed;
                state.Foreground = Brushes.Wheat;
                state.Text = Installer.IsEnglish ? "Uninstalled" : "تمت إزالة التعريب";
                detail.Text = message;
            } else {
                ApplyStatusUi(status, message);
            }
        } catch (Exception error) {
            exitCode = 1;
            progress.Visibility = Visibility.Collapsed;
            rebuildPanel.Visibility = Visibility.Collapsed;
            playGame.Visibility = Visibility.Collapsed;
            state.Foreground = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#F85149"));
            state.Text = uninstallMode
                ? (Installer.IsEnglish ? "Uninstall Failed" : "تعذّرت الإزالة")
                : (checkOnly ? (Installer.IsEnglish ? "Verify Failed" : "تعذّر إكمال الفحص")
                             : (Installer.IsEnglish ? "Install Failed" : "تعذّر إكمال التثبيت"));
            detail.Text = Installer.ErrorText(error);
        } finally {
            busy = false;
            browse.IsEnabled = install.IsEnabled = verify.IsEnabled = uninstall.IsEnabled = true;
        }
    }

    internal static int DryRun()
    {
        var view = new ArabicWindow(false);
        Installer.IsEnglish = true;
        view.ApplyLanguage();
        Installer.IsEnglish = false;
        view.ApplyLanguage();
        Console.WriteLine("PORTABLE_DRY_RUN_OK: Controls={0}, BuildDetected={1}",
            view.resolvedControls.Count, view.selected ?? "");
        return 0;
    }

    internal static int Show(bool verifyMode)
    {
        var view = new ArabicWindow(verifyMode);
        new Application().Run(view.window);
        return view.exitCode;
    }
}
