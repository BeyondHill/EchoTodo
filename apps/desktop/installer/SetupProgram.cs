// EchoTodo Self-Contained Windows Setup & Uninstaller (zh-CN / en / ja / ko)
// Compiled during packaging via Windows built-in .NET Framework 4.x csc.exe (zero external dependencies).
using System;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("EchoTodo Setup")]
[assembly: AssemblyDescription("EchoTodo Windows Desktop Installer")]
[assembly: AssemblyCompany("EchoTodo")]
[assembly: AssemblyProduct("EchoTodo")]
[assembly: AssemblyVersion("0.3.1.0")]
[assembly: AssemblyFileVersion("0.3.1.0")]

namespace EchoTodoSetup
{
    internal sealed class SetupCopy
    {
        public string AppDisplayName;
        public string ShortcutName;
        public string WindowTitle;
        public string Subtitle;
        public string DirLabel;
        public string BrowseBtn;
        public string DesktopShortcutChk;
        public string LaunchAfterChk;
        public string InstallBtn;
        public string InstallingBtn;
        public string CancelBtn;
        public string DoneStatus;
        public string UninstallConfirm;
        public string UninstallDone;
        public string ErrorTitle;

        public static SetupCopy Current(string version)
        {
            string lang = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName.ToLowerInvariant();
            if (lang == "zh")
            {
                return new SetupCopy
                {
                    AppDisplayName = "回响 EchoTodo",
                    ShortcutName = "回响 EchoTodo",
                    WindowTitle = "回响 EchoTodo 安装向导 v" + version,
                    Subtitle = "记下事情，逐件完成 · 含 Windows 右上角置顶悬浮便签",
                    DirLabel = "安装位置（无需管理员权限）：",
                    BrowseBtn = "浏览...",
                    DesktopShortcutChk = "创建桌面快捷方式",
                    LaunchAfterChk = "安装完成后立即启动 回响 EchoTodo",
                    InstallBtn = "立即安装",
                    InstallingBtn = "正在安装...",
                    CancelBtn = "取消",
                    DoneStatus = "安装完成！",
                    UninstallConfirm = "确定要从当前电脑卸载「回响 EchoTodo」客户端吗？（你的本地任务与备份数据不会被删除）",
                    UninstallDone = "回响 EchoTodo 已卸载完成。",
                    ErrorTitle = "安装提示"
                };
            }
            if (lang == "ja")
            {
                return new SetupCopy
                {
                    AppDisplayName = "EchoTodo",
                    ShortcutName = "EchoTodo",
                    WindowTitle = "EchoTodo セットアップ v" + version,
                    Subtitle = "書き留めて、ひとつずつ · 右上常駐の半透明「付箋モード」搭載",
                    DirLabel = "インストール先（管理者権限不要）：",
                    BrowseBtn = "参照...",
                    DesktopShortcutChk = "デスクトップにショートカットを作成",
                    LaunchAfterChk = "完了後に EchoTodo を起動する",
                    InstallBtn = "インストール",
                    InstallingBtn = "インストール中...",
                    CancelBtn = "キャンセル",
                    DoneStatus = "インストールが完了しました！",
                    UninstallConfirm = "EchoTodo をアンインストールしますか？（保存済みのタスクデータは削除されません）",
                    UninstallDone = "EchoTodo のアンインストールが完了しました。",
                    ErrorTitle = "セットアップ"
                };
            }
            if (lang == "ko")
            {
                return new SetupCopy
                {
                    AppDisplayName = "EchoTodo",
                    ShortcutName = "EchoTodo",
                    WindowTitle = "EchoTodo 설치 마법사 v" + version,
                    Subtitle = "하나씩 적고, 차근차근 완성하기 · 우측 상단 항상 위 스티커 메모 포함",
                    DirLabel = "설치 경로 (관리자 권한 불필요):",
                    BrowseBtn = "찾아보기...",
                    DesktopShortcutChk = "바탕화면 바로가기 만들기",
                    LaunchAfterChk = "설치 완료 후 EchoTodo 바로 실행",
                    InstallBtn = "설치하기",
                    InstallingBtn = "설치 중...",
                    CancelBtn = "취소",
                    DoneStatus = "설치가 완료되었습니다!",
                    UninstallConfirm = "EchoTodo 데스크톱 앱을 제거하시겠습니까? (저장된 로컬 할 일 데이터는 유지됩니다)",
                    UninstallDone = "EchoTodo 제거가 완료되었습니다.",
                    ErrorTitle = "설치 안내"
                };
            }
            return new SetupCopy
            {
                AppDisplayName = "EchoTodo",
                ShortcutName = "EchoTodo",
                WindowTitle = "EchoTodo Setup v" + version,
                Subtitle = "Write it down, finish one by one · With Always-on-Top Sticky Note",
                DirLabel = "Install location (no admin privileges required):",
                BrowseBtn = "Browse...",
                DesktopShortcutChk = "Create desktop shortcut",
                LaunchAfterChk = "Launch EchoTodo when installation finishes",
                InstallBtn = "Install Now",
                InstallingBtn = "Installing...",
                CancelBtn = "Cancel",
                DoneStatus = "Installation complete!",
                UninstallConfirm = "Uninstall EchoTodo from your computer? (Your local tasks and backups will not be deleted.)",
                UninstallDone = "EchoTodo has been uninstalled.",
                ErrorTitle = "EchoTodo Setup"
            };
        }
    }

    internal static class InstallerOps
    {
        public const string ExeName = "echotodo_desktop.exe";
        public const string UninstallerName = "Uninstall-EchoTodo.exe";
        public const string UninstallRegKey = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\EchoTodo";

        public static string DefaultInstallDir()
        {
            string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            return Path.Combine(localAppData, "Programs", "EchoTodo");
        }

        public static void StopRunningApp()
        {
            try
            {
                foreach (Process p in Process.GetProcessesByName("echotodo_desktop"))
                {
                    try
                    {
                        if (!p.HasExited)
                        {
                            p.CloseMainWindow();
                            if (!p.WaitForExit(1500))
                            {
                                p.Kill();
                                p.WaitForExit(1500);
                            }
                        }
                    }
                    catch { }
                }
            }
            catch { }
        }

        public static void CreateShortcut(string lnkPath, string targetExe, string workingDir, string description)
        {
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) return;
            object shell = Activator.CreateInstance(shellType);
            try
            {
                object shortcut = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
                Type scType = shortcut.GetType();
                scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, shortcut, new object[] { targetExe });
                scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, shortcut, new object[] { workingDir });
                scType.InvokeMember("Description", BindingFlags.SetProperty, null, shortcut, new object[] { description });
                scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, shortcut, new object[] { targetExe + ",0" });
                scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, shortcut, null);
            }
            finally
            {
                if (Marshal.IsComObject(shell)) Marshal.ReleaseComObject(shell);
            }
        }

        public static void InstallPayload(
            string targetDir,
            string version,
            SetupCopy copy,
            bool createDesktopShortcut,
            Action<int, string> onProgress,
            bool registerSystemEntries = true)
        {
            StopRunningApp();
            Directory.CreateDirectory(targetDir);

            long totalBytes = 0;
            Assembly asm = Assembly.GetExecutingAssembly();
            using (Stream res = asm.GetManifestResourceStream("EchoTodo.Payload.zip"))
            {
                if (res == null)
                {
                    throw new InvalidOperationException("Embedded payload resource not found.");
                }
                using (ZipArchive archive = new ZipArchive(res, ZipArchiveMode.Read))
                {
                    int totalEntries = Math.Max(1, archive.Entries.Count);
                    int index = 0;
                    string fullTargetRoot = Path.GetFullPath(targetDir);
                    if (!fullTargetRoot.EndsWith(Path.DirectorySeparatorChar.ToString()))
                    {
                        fullTargetRoot += Path.DirectorySeparatorChar;
                    }

                    foreach (ZipArchiveEntry entry in archive.Entries)
                    {
                        index++;
                        string relative = entry.FullName.Replace('/', Path.DirectorySeparatorChar);
                        string destPath = Path.GetFullPath(Path.Combine(targetDir, relative));
                        if (!destPath.StartsWith(fullTargetRoot, StringComparison.OrdinalIgnoreCase))
                        {
                            continue;
                        }
                        if (string.IsNullOrEmpty(entry.Name))
                        {
                            Directory.CreateDirectory(destPath);
                            continue;
                        }
                        string parent = Path.GetDirectoryName(destPath);
                        if (!string.IsNullOrEmpty(parent))
                        {
                            Directory.CreateDirectory(parent);
                        }
                        for (int attempt = 0; attempt < 15; attempt++)
                        {
                            try
                            {
                                entry.ExtractToFile(destPath, true);
                                break;
                            }
                            catch (IOException)
                            {
                                if (attempt == 14) throw;
                                System.Threading.Thread.Sleep(200);
                            }
                        }
                        totalBytes += entry.Length;

                        if (onProgress != null)
                        {
                            int pct = Math.Min(95, (index * 95) / totalEntries);
                            onProgress(pct, entry.Name);
                        }
                    }
                }
            }

            string appExe = Path.Combine(targetDir, ExeName);
            string uninstallerPath = Path.Combine(targetDir, UninstallerName);
            try
            {
                string selfPath = Application.ExecutablePath;
                if (!string.Equals(Path.GetFullPath(selfPath), Path.GetFullPath(uninstallerPath), StringComparison.OrdinalIgnoreCase))
                {
                    File.Copy(selfPath, uninstallerPath, true);
                }
            }
            catch { }

            if (!registerSystemEntries)
            {
                if (onProgress != null) onProgress(100, copy.DoneStatus);
                return;
            }

            string startMenuDir = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            if (!string.IsNullOrEmpty(startMenuDir))
            {
                string startLnk = Path.Combine(startMenuDir, copy.ShortcutName + ".lnk");
                try { CreateShortcut(startLnk, appExe, targetDir, copy.Subtitle); } catch { }
            }

            if (createDesktopShortcut)
            {
                string desktopDir = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                if (!string.IsNullOrEmpty(desktopDir))
                {
                    string deskLnk = Path.Combine(desktopDir, copy.ShortcutName + ".lnk");
                    try { CreateShortcut(deskLnk, appExe, targetDir, copy.Subtitle); } catch { }
                }
            }

            try
            {
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(UninstallRegKey))
                {
                    if (key != null)
                    {
                        key.SetValue("DisplayName", copy.AppDisplayName);
                        key.SetValue("DisplayVersion", version);
                        key.SetValue("Publisher", "EchoTodo");
                        key.SetValue("DisplayIcon", appExe);
                        key.SetValue("InstallLocation", targetDir);
                        key.SetValue("UninstallString", "\"" + uninstallerPath + "\" --uninstall");
                        key.SetValue("URLInfoAbout", "https://echotodo.pdurl.cn");
                        key.SetValue("NoModify", 1, RegistryValueKind.DWord);
                        key.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                        key.SetValue("EstimatedSize", (int)Math.Max(1024, totalBytes / 1024), RegistryValueKind.DWord);
                    }
                }
            }
            catch { }

            if (onProgress != null) onProgress(100, copy.DoneStatus);
        }

        public static void RunUninstall(SetupCopy copy, bool silent)
        {
            if (!silent)
            {
                DialogResult ans = MessageBox.Show(
                    copy.UninstallConfirm,
                    copy.AppDisplayName,
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question);
                if (ans != DialogResult.Yes) return;
            }

            StopRunningApp();

            string installDir = null;
            try
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(UninstallRegKey))
                {
                    if (key != null)
                    {
                        installDir = key.GetValue("InstallLocation") as string;
                    }
                }
                Registry.CurrentUser.DeleteSubKeyTree(UninstallRegKey, false);
            }
            catch { }

            if (string.IsNullOrEmpty(installDir))
            {
                string selfDir = Path.GetDirectoryName(Application.ExecutablePath);
                if (!string.IsNullOrEmpty(selfDir) && File.Exists(Path.Combine(selfDir, ExeName)))
                {
                    installDir = selfDir;
                }
            }

            foreach (string name in new[] { "回响 EchoTodo.lnk", "EchoTodo.lnk" })
            {
                try
                {
                    string sm = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), name);
                    if (File.Exists(sm)) File.Delete(sm);
                }
                catch { }
                try
                {
                    string dk = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), name);
                    if (File.Exists(dk)) File.Delete(dk);
                }
                catch { }
            }

            if (!silent)
            {
                MessageBox.Show(copy.UninstallDone, copy.AppDisplayName, MessageBoxButtons.OK, MessageBoxIcon.Information);
            }

            if (!string.IsNullOrEmpty(installDir) && Directory.Exists(installDir))
            {
                try
                {
                    ProcessStartInfo psi = new ProcessStartInfo("cmd.exe",
                        "/c ping 127.0.0.1 -n 3 > nul & rmdir /s /q \"" + installDir + "\"")
                    {
                        CreateNoWindow = true,
                        UseShellExecute = false,
                        WindowStyle = ProcessWindowStyle.Hidden
                    };
                    Process.Start(psi);
                }
                catch { }
            }
        }
    }

    internal sealed class SetupForm : Form
    {
        private readonly SetupCopy _copy;
        private readonly string _version;
        private readonly TextBox _dirBox;
        private readonly Button _browseBtn;
        private readonly CheckBox _desktopChk;
        private readonly CheckBox _launchChk;
        private readonly ProgressBar _progress;
        private readonly Label _statusLabel;
        private readonly Button _installBtn;
        private readonly Button _cancelBtn;
        private bool _installing;

        public SetupForm(SetupCopy copy, string version, string initialDir, bool autoUpgrade)
        {
            _copy = copy;
            _version = version;

            Text = copy.WindowTitle;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = true;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.FromArgb(250, 248, 242);
            ForeColor = Color.FromArgb(48, 51, 64);
            Font = new Font("Segoe UI", 9.5F, FontStyle.Regular, GraphicsUnit.Point);
            ClientSize = new Size(520, 315);

            try
            {
                Icon selfIcon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
                if (selfIcon != null) Icon = selfIcon;
            }
            catch { }

            Panel header = new Panel
            {
                Dock = DockStyle.Top,
                Height = 82,
                BackColor = Color.FromArgb(244, 241, 233),
                Padding = new Padding(22, 16, 22, 12)
            };

            PictureBox iconBox = new PictureBox
            {
                Location = new Point(22, 19),
                Size = new Size(44, 44),
                SizeMode = PictureBoxSizeMode.Zoom
            };
            if (Icon != null) iconBox.Image = Icon.ToBitmap();

            Label titleLbl = new Label
            {
                Text = copy.AppDisplayName + "  v" + version,
                Font = new Font("Segoe UI", 14F, FontStyle.Bold, GraphicsUnit.Point),
                ForeColor = Color.FromArgb(40, 94, 137),
                AutoSize = true,
                Location = new Point(78, 17)
            };

            Label subLbl = new Label
            {
                Text = copy.Subtitle,
                Font = new Font("Segoe UI", 9F, FontStyle.Regular, GraphicsUnit.Point),
                ForeColor = Color.FromArgb(107, 106, 114),
                AutoSize = true,
                Location = new Point(80, 46)
            };

            header.Controls.Add(iconBox);
            header.Controls.Add(titleLbl);
            header.Controls.Add(subLbl);
            Controls.Add(header);

            Label dirLbl = new Label
            {
                Text = copy.DirLabel,
                AutoSize = true,
                Location = new Point(24, 98)
            };
            Controls.Add(dirLbl);

            _dirBox = new TextBox
            {
                Text = string.IsNullOrWhiteSpace(initialDir) ? InstallerOps.DefaultInstallDir() : initialDir,
                Location = new Point(24, 122),
                Size = new Size(376, 27)
            };
            Controls.Add(_dirBox);

            _browseBtn = new Button
            {
                Text = copy.BrowseBtn,
                Location = new Point(408, 120),
                Size = new Size(88, 29),
                FlatStyle = FlatStyle.System
            };
            _browseBtn.Click += OnBrowse;
            Controls.Add(_browseBtn);

            _desktopChk = new CheckBox
            {
                Text = copy.DesktopShortcutChk,
                Checked = true,
                AutoSize = true,
                Location = new Point(26, 162)
            };
            Controls.Add(_desktopChk);

            _launchChk = new CheckBox
            {
                Text = copy.LaunchAfterChk,
                Checked = true,
                AutoSize = true,
                Location = new Point(26, 188)
            };
            Controls.Add(_launchChk);

            _progress = new ProgressBar
            {
                Location = new Point(24, 222),
                Size = new Size(472, 16),
                Minimum = 0,
                Maximum = 100,
                Value = 0
            };
            Controls.Add(_progress);

            _statusLabel = new Label
            {
                Text = "",
                AutoSize = false,
                Location = new Point(24, 242),
                Size = new Size(472, 18),
                ForeColor = Color.FromArgb(107, 106, 114),
                Font = new Font("Segoe UI", 8.5F, FontStyle.Regular, GraphicsUnit.Point)
            };
            Controls.Add(_statusLabel);

            _installBtn = new Button
            {
                Text = copy.InstallBtn,
                Location = new Point(292, 268),
                Size = new Size(106, 33),
                BackColor = Color.FromArgb(40, 94, 137),
                ForeColor = Color.White,
                FlatStyle = FlatStyle.Flat
            };
            _installBtn.FlatAppearance.BorderSize = 0;
            _installBtn.Click += OnInstall;
            Controls.Add(_installBtn);

            _cancelBtn = new Button
            {
                Text = copy.CancelBtn,
                Location = new Point(406, 268),
                Size = new Size(90, 33),
                FlatStyle = FlatStyle.System
            };
            _cancelBtn.Click += (s, e) => { if (!_installing) Close(); };
            Controls.Add(_cancelBtn);

            AcceptButton = _installBtn;
            if (autoUpgrade)
            {
                Shown += (s, e) => OnInstall(this, EventArgs.Empty);
            }
        }

        private void OnBrowse(object sender, EventArgs e)
        {
            using (FolderBrowserDialog dlg = new FolderBrowserDialog())
            {
                dlg.SelectedPath = _dirBox.Text;
                if (dlg.ShowDialog(this) == DialogResult.OK && !string.IsNullOrWhiteSpace(dlg.SelectedPath))
                {
                    string chosen = dlg.SelectedPath.Trim();
                    if (!chosen.EndsWith("EchoTodo", StringComparison.OrdinalIgnoreCase))
                    {
                        chosen = Path.Combine(chosen, "EchoTodo");
                    }
                    _dirBox.Text = chosen;
                }
            }
        }

        private async void OnInstall(object sender, EventArgs e)
        {
            if (_installing) return;
            string targetDir = _dirBox.Text.Trim();
            if (string.IsNullOrEmpty(targetDir)) return;

            _installing = true;
            _dirBox.Enabled = false;
            _browseBtn.Enabled = false;
            _desktopChk.Enabled = false;
            _launchChk.Enabled = false;
            _cancelBtn.Enabled = false;
            _installBtn.Enabled = false;
            _installBtn.Text = _copy.InstallingBtn;

            bool makeDesktop = _desktopChk.Checked;
            bool launchAfter = _launchChk.Checked;

            try
            {
                await Task.Run(() =>
                {
                    InstallerOps.InstallPayload(targetDir, _version, _copy, makeDesktop, (pct, msg) =>
                    {
                        try
                        {
                            BeginInvoke((Action)(() =>
                            {
                                _progress.Value = Math.Max(0, Math.Min(100, pct));
                                _statusLabel.Text = msg;
                            }));
                        }
                        catch { }
                    });
                });

                if (launchAfter)
                {
                    string exePath = Path.Combine(targetDir, InstallerOps.ExeName);
                    if (File.Exists(exePath))
                    {
                        Process.Start(new ProcessStartInfo(exePath) { WorkingDirectory = targetDir, UseShellExecute = true });
                    }
                }
                Close();
            }
            catch (Exception ex)
            {
                _installing = false;
                _dirBox.Enabled = true;
                _browseBtn.Enabled = true;
                _desktopChk.Enabled = true;
                _launchChk.Enabled = true;
                _cancelBtn.Enabled = true;
                _installBtn.Enabled = true;
                _installBtn.Text = _copy.InstallBtn;
                MessageBox.Show(this, ex.Message, _copy.ErrorTitle, MessageBoxButtons.OK, MessageBoxIcon.Error);
            }
        }
    }

    internal static class Program
    {
        [DllImport("user32.dll")]
        private static extern bool SetProcessDPIAware();

        [STAThread]
        private static int Main(string[] args)
        {
            try { SetProcessDPIAware(); } catch { }
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string version = Assembly.GetExecutingAssembly().GetName().Version.ToString(3);
            SetupCopy copy = SetupCopy.Current(version);

            bool isUninstall = false;
            bool isSilent = false;
            bool isSmokeTest = false;
            bool isAutoUpgrade = false;
            string customDir = null;

            foreach (string raw in args)
            {
                string a = (raw ?? "").Trim();
                if (a.Equals("--uninstall", StringComparison.OrdinalIgnoreCase) || a.Equals("/uninstall", StringComparison.OrdinalIgnoreCase))
                {
                    isUninstall = true;
                }
                else if (a.Equals("--auto-upgrade", StringComparison.OrdinalIgnoreCase))
                {
                    isAutoUpgrade = true;
                }
                else if (a.Equals("--smoke-test", StringComparison.OrdinalIgnoreCase))
                {
                    isSmokeTest = true;
                    isSilent = true;
                }
                else if (a.Equals("--silent", StringComparison.OrdinalIgnoreCase) || a.Equals("/S", StringComparison.OrdinalIgnoreCase) || a.Equals("/VERYSILENT", StringComparison.OrdinalIgnoreCase))
                {
                    isSilent = true;
                }
                else if (a.StartsWith("--dir=", StringComparison.OrdinalIgnoreCase))
                {
                    customDir = a.Substring(6).Trim('"');
                }
            }

            if (isUninstall)
            {
                InstallerOps.RunUninstall(copy, isSilent);
                return 0;
            }

            if (isSilent)
            {
                string dir = string.IsNullOrEmpty(customDir) ? InstallerOps.DefaultInstallDir() : customDir;
                InstallerOps.InstallPayload(dir, version, copy, !isSmokeTest, null, !isSmokeTest);
                return 0;
            }

            Application.Run(new SetupForm(copy, version, customDir, isAutoUpgrade));
            return 0;
        }
    }
}
