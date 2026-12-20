using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace RushRevenueLauncher
{
    static class Program
    {
#if SERVER
        internal const string Kind = "Server";
#else
        internal const string Kind = "Client";
#endif
        internal static readonly string AppDirectory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "RushRevenue", Kind + "Launcher");
        internal static readonly string DefaultGameDirectory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "RushRevenue", Kind);
        internal static readonly string ReleaseVersion = typeof(Program).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>().InformationalVersion;

        internal static string Resource(string name)
        {
            using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
            using (var reader = new StreamReader(stream, Encoding.UTF8)) return reader.ReadToEnd();
        }

        internal static string Hash(byte[] bytes)
        {
            using (var sha = SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-", "").ToLowerInvariant();
        }

        [STAThread]
        static int Main(string[] args)
        {
            if (args.Contains("--self-test"))
            {
                if (args.Length == 2) PackageCredits.Verify(args[1]);
                var metadata = new JavaScriptSerializer().Deserialize<Dictionary<string, string>>(Resource("metadata.json"));
                if (metadata["version"] != ReleaseVersion || (args.Length == 2 && VersionLabel.ReadVersion(args[1]) != ReleaseVersion)) return 1;
                using (var form = CreateForm(true)) {
                    var version = form.Controls.OfType<VersionLabel>().Single();
                    if (version.Text != "Launcher  " + VersionLabel.Display(ReleaseVersion)) return 1;
                }
#if SERVER
                var roster = new JavaScriptSerializer().Deserialize<Dictionary<string,object>>("{\"players\":[{\"id\":\"test\"}]}");
                if(ServerForm.PlayerRows(roster["players"]).Single()["id"].ToString()!="test")return 1;
#endif
                return Resource("bootstrap.ps1").Contains("Get-VerifiedStartup") && Resource("startup.ps1").Contains("Start-" + Kind) && metadata["digest"].Length == 64 ? 0 : 1;
            }
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            if (args.Length == 2 && args[0] == "--render-preview")
            {
                using (var form = CreateForm(true))
                using (var image = new Bitmap(form.ClientSize.Width, form.ClientSize.Height))
                {
                    var handle = form.Handle;
                    using (var graphics = Graphics.FromImage(image)) graphics.Clear(form.BackColor);
                    foreach (Control control in form.Controls)
                    {
                        var childHandle = control.Handle;
                        control.DrawToBitmap(image, control.Bounds);
                    }
                    image.Save(args[1], System.Drawing.Imaging.ImageFormat.Png);
                }
                return 0;
            }
            Application.Run(CreateForm());
            return 0;
        }

        static Form CreateForm(bool preview = false)
        {
#if SERVER
            return new ServerForm();
#else
            return new LauncherForm(preview);
#endif
        }

        internal static ProcessStartInfo StartupProcess(string destination)
        {
            string bootstrap = Resource("bootstrap.ps1");
            string startup = Resource("startup.ps1");
            var metadata = new JavaScriptSerializer().Deserialize<Dictionary<string, string>>(Resource("metadata.json"));
            string scripts = Path.Combine(AppDirectory, "scripts", Hash(Encoding.UTF8.GetBytes(bootstrap + startup)));
            Directory.CreateDirectory(scripts);
            string bootstrapFile = Path.Combine(scripts, "bootstrap.ps1");
            string startupFile = Path.Combine(scripts, "startup.ps1");
            File.WriteAllText(bootstrapFile, bootstrap, new UTF8Encoding(false));
            File.WriteAllText(startupFile, startup, new UTF8Encoding(false));
            ShellUpdate.TrimCache(scripts);
            string command = "$ErrorActionPreference='Stop'; & ([scriptblock]::Create((Get-Content -LiteralPath $env:RRO_BOOTSTRAP_FILE -Raw))) (Get-Content -LiteralPath $env:RRO_FALLBACK_FILE -Raw)";
            var info = new ProcessStartInfo("powershell.exe", "-NoProfile -NonInteractive -EncodedCommand " + Convert.ToBase64String(Encoding.Unicode.GetBytes(command)))
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            info.EnvironmentVariables["RRO_KIND"] = Kind;
            info.EnvironmentVariables["RRO_GUI_LAUNCHER"] = "1";
#if !SERVER
            info.EnvironmentVariables["RRO_CLIENT_ROOT"] = destination;
#endif
            info.EnvironmentVariables["RRO_INITIAL_TAG"] = metadata["tag"];
            info.EnvironmentVariables["RRO_INITIAL_DIGEST"] = metadata["digest"];
            info.EnvironmentVariables["RRO_UPDATE_LIBRARY"] = "";
            info.EnvironmentVariables["RRO_RUN_LOCAL"] = "";
            info.EnvironmentVariables["RRO_BOOTSTRAP_FILE"] = bootstrapFile;
            info.EnvironmentVariables["RRO_FALLBACK_FILE"] = startupFile;
            return info;
        }
    }

    static class ShellUpdate
    {
        static bool Linked(FileSystemInfo item)
        {
            return (item.Attributes & FileAttributes.ReparsePoint) != 0;
        }

        // Never sweep an installation directory. Each cache entry must still
        // match its content-derived name. Locked entries wait for next launch.
        internal static void TrimCache(string currentScripts)
        {
            try {
                if (Linked(new DirectoryInfo(Program.AppDirectory))) return;
                var scripts = new DirectoryInfo(currentScripts).Parent;
                if (!Linked(scripts)) foreach (var dir in scripts.GetDirectories()) {
                    if (dir.Name.Length != 64 || Linked(dir) || String.Equals(dir.FullName, currentScripts, StringComparison.OrdinalIgnoreCase)) continue;
                    var bootstrap = new FileInfo(Path.Combine(dir.FullName, "bootstrap.ps1"));
                    var startup = new FileInfo(Path.Combine(dir.FullName, "startup.ps1"));
                    if (!bootstrap.Exists || !startup.Exists || Linked(bootstrap) || Linked(startup) || dir.GetFileSystemInfos().Length != 2) continue;
                    if (Program.Hash(Encoding.UTF8.GetBytes(File.ReadAllText(bootstrap.FullName) + File.ReadAllText(startup.FullName))) != dir.Name) continue;
                    bootstrap.Delete();
                    startup.Delete();
                    dir.Delete();
                }
                var cache = new DirectoryInfo(Path.Combine(Program.AppDirectory, "shell-cache"));
                if (!cache.Exists || Linked(cache)) return;
                foreach (var app in cache.GetFiles("*.exe")) {
                    if (app.Name.Length != 68 || Linked(app) || app.Length > 20 * 1024 * 1024 ||
                        String.Equals(app.FullName, Application.ExecutablePath, StringComparison.OrdinalIgnoreCase)) continue;
                    if (Program.Hash(File.ReadAllBytes(app.FullName)) + ".exe" == app.Name) app.Delete();
                }
            } catch (IOException) { } catch (UnauthorizedAccessException) { }
        }

        static byte[] Get(string url, int maximum)
        {
            var request = (HttpWebRequest)WebRequest.Create(url);
            request.UserAgent = "RRO-Windows-Launcher";
            request.Timeout = 10000;
            request.ReadWriteTimeout = 15000;
            using (var response = (HttpWebResponse)request.GetResponse())
            using (var stream = response.GetResponseStream())
            using (var output = new MemoryStream())
            {
                var buffer = new byte[8192];
                int count;
                while ((count = stream.Read(buffer, 0, buffer.Length)) > 0)
                {
                    if (output.Length + count > maximum) throw new InvalidDataException("Launcher update is too large.");
                    output.Write(buffer, 0, count);
                }
                return output.ToArray();
            }
        }

        static string Text(Dictionary<string, object> data, string key)
        {
            object value;
            return data.TryGetValue(key, out value) && value != null ? Convert.ToString(value) : "";
        }

        static bool Ready(Dictionary<string, object> asset)
        {
            return Text(asset, "state") == "uploaded" && System.Text.RegularExpressions.Regex.IsMatch(Text(asset, "digest"), "^sha256:[0-9a-f]{64}$");
        }

        internal static string FindNewShell()
        {
            var serializer = new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 };
            var releases = (object[])serializer.DeserializeObject(Encoding.UTF8.GetString(Get("https://api.github.com/repos/Maergoth/rro/releases?per_page=100", 8 * 1024 * 1024)));
            foreach (var release in releases.Cast<Dictionary<string, object>>().Where(r => !Convert.ToBoolean(r["draft"]) && !String.IsNullOrEmpty(Text(r, "published_at"))).OrderByDescending(r => Text(r, "published_at")))
            {
                var assets = ((object[])release["assets"]).Cast<Dictionary<string, object>>().Where(Ready).ToList();
                if (!assets.Any(a => Text(a, "name") == "RRO-Client-Windows.zip") || !assets.Any(a => Text(a, "name") == "RRO-Server-Windows.zip")) continue;
                var app = assets.FirstOrDefault(a => Text(a, "name") == "RRO-" + Program.Kind + ".exe");
                if (app == null) continue;
                string digest = Text(app, "digest").Substring(7);
                if (Program.Hash(File.ReadAllBytes(Application.ExecutablePath)) == digest) return null;
                var url = new Uri(Text(app, "browser_download_url"));
                if (url.Scheme != "https" || url.Host != "github.com" || !url.AbsolutePath.StartsWith("/Maergoth/rro/releases/download/", StringComparison.Ordinal)) throw new InvalidDataException("Unexpected launcher update URL.");
                string cache = Path.Combine(Program.AppDirectory, "shell-cache");
                Directory.CreateDirectory(cache);
                string destination = Path.Combine(cache, digest + ".exe");
                if (!File.Exists(destination) || Program.Hash(File.ReadAllBytes(destination)) != digest)
                {
                    byte[] bytes = Get(url.AbsoluteUri, 20 * 1024 * 1024);
                    if (Program.Hash(bytes) != digest) throw new InvalidDataException("Launcher update integrity check failed.");
                    string temporary = Path.Combine(cache, Guid.NewGuid().ToString("N") + ".tmp");
                    File.WriteAllBytes(temporary, bytes);
                    try
                    {
                        if (File.Exists(destination)) File.Delete(destination);
                        File.Move(temporary, destination);
                    }
                    finally { if (File.Exists(temporary)) File.Delete(temporary); }
                }
                return destination;
            }
            return null;
        }
    }

    // The shell updates before the game. Surface a different package while it
    // is still installed or running, including when the updater falls back.
    sealed class VersionLabel : Label
    {
        string lastPath, installed;
        internal VersionLabel()
        {
            Font = new Font("Segoe UI", 9);
            ForeColor = Color.FromArgb(180, 207, 208);
            TextAlign = ContentAlignment.MiddleRight;
            UseMnemonic = false;
            AutoEllipsis = true;
            ShowBuild(null, false);
        }
        internal static string Display(string version)
        {
            return "v" + version.Replace("+build.", "   ·   Build ");
        }
        internal static string ReadVersion(string path)
        {
            try {
                var stamp = new FileInfo(Path.Combine(path, "rro-release.json"));
                if (stamp.Exists && stamp.Length <= 1024 && (stamp.Attributes & FileAttributes.ReparsePoint) == 0) {
                    var data = new JavaScriptSerializer().Deserialize<Dictionary<string,string>>(File.ReadAllText(stamp.FullName));
                    string version;
                    if (data != null && data.TryGetValue("version", out version) && version != null &&
                        System.Text.RegularExpressions.Regex.IsMatch(version, @"^[0-9a-zA-Z.-]+\+build\.\d+\.\d+$")) return version;
                }
            } catch (IOException) { } catch (UnauthorizedAccessException) { }
              catch (ArgumentException) { } catch (InvalidOperationException) { }
            return null;
        }
        internal void ShowBuild(string path, bool running)
        {
            if (lastPath != path) {
                lastPath = path;
                installed = String.IsNullOrEmpty(path) ? null : ReadVersion(path);
            }
            string title = "Launcher  " + Display(Program.ReleaseVersion);
            if (!String.IsNullOrEmpty(path) && installed != Program.ReleaseVersion)
                title += Environment.NewLine + (running ? "Running  " : "Installed  ") + (installed == null ? "Version unavailable" : Display(installed));
            Text = title;
        }
    }

    sealed class LauncherForm : Form
    {
        readonly TextBox installPath = new TextBox();
        readonly Button browse = new Button();
        readonly Button play = new Button();
        readonly Button openFolder = new Button();
        readonly Button credits = new Button();
        readonly CheckBox desktopShortcut = new CheckBox();
        readonly Label status = new Label();
        readonly VersionLabel version = new VersionLabel();
        readonly ProgressBar progress = new ProgressBar();
        readonly string settings = Path.Combine(Program.AppDirectory, "install-path.txt");
        readonly Color mint = Color.FromArgb(120, 201, 171);
        readonly Color ink = Color.FromArgb(13, 29, 35);
        bool busy;

        public LauncherForm(bool preview = false)
        {
            Text = "Rush & Revenue Online";
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            ClientSize = new Size(610, 338);
            BackColor = ink;
            ForeColor = Color.FromArgb(231, 229, 213);
            Font = new Font("Segoe UI", 10);
            AutoScaleMode = AutoScaleMode.Dpi;
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);

            var header = new Label { Text = "RUSH & REVENUE", UseMnemonic = false, Font = new Font("Segoe UI Semibold", 25), AutoSize = true, Location = new Point(30, 23), ForeColor = Color.FromArgb(239, 188, 84) };
            var subtitle = new Label { Text = "O N L I N E", AutoSize = true, Location = new Point(34, 71), ForeColor = mint, Font = new Font("Segoe UI Semibold", 10) };
            version.SetBounds(318, 31, 260, 53);
            Controls.Add(version);
            var divider = new Panel { BackColor = Color.FromArgb(46, 69, 73), Location = new Point(32, 104), Size = new Size(546, 1) };
            var location = new Label { Text = "Installation folder", AutoSize = true, Location = new Point(32, 122) };
            installPath.SetBounds(32, 151, 439, 30);
            installPath.BackColor = Color.FromArgb(27, 48, 55);
            installPath.ForeColor = ForeColor;
            installPath.BorderStyle = BorderStyle.FixedSingle;
            installPath.Text = Program.DefaultGameDirectory;
            if (!preview && File.Exists(settings)) {
                try { installPath.Text = File.ReadAllText(settings).Trim(); }
                catch (IOException) { }
                catch (UnauthorizedAccessException) { }
            }
            StyleButton(browse, "Browse…", 481, 149, 97, 31, false);
            browse.Click += Browse;
            StyleButton(openFolder, "Open folder", 32, 195, 120, 30, false);
            StyleButton(credits, "Credits", 481, 195, 97, 30, false);
            credits.Enabled = false;
            credits.Click += (sender, e) => PackageCredits.Browse(this, installPath.Text);
            openFolder.Click += (sender, e) => { if (Directory.Exists(installPath.Text)) Process.Start("explorer.exe", "\"" + installPath.Text + "\""); };
            desktopShortcut.Text = "Create desktop shortcut";
            desktopShortcut.AutoSize = true;
            desktopShortcut.Checked = true;
            desktopShortcut.Location = new Point(175, 201);
            status.SetBounds(32, 247, 374, 45);
            status.UseMnemonic = false;
            status.Text = "Checking for launcher updates…";
            status.ForeColor = Color.FromArgb(180, 199, 200);
            progress.SetBounds(32, 299, 374, 7);
            progress.Style = ProgressBarStyle.Marquee;
            StyleButton(play, "Install & play", 430, 247, 148, 59, true);
            play.Enabled = false;
            play.Click += Play;
            Controls.AddRange(new Control[] { header, subtitle, divider, location, installPath, browse, openFolder, desktopShortcut, credits, status, progress, play });
            Shown += async (sender, e) => await CheckShell();
            installPath.TextChanged += (sender, e) => RefreshPlayLabel();
        }

        void StyleButton(Button button, string text, int x, int y, int width, int height, bool primary)
        {
            button.Text = text;
            button.UseMnemonic = false;
            button.SetBounds(x, y, width, height);
            button.FlatStyle = FlatStyle.Flat;
            button.FlatAppearance.BorderSize = primary ? 0 : 1;
            button.FlatAppearance.BorderColor = Color.FromArgb(73, 102, 105);
            button.BackColor = primary ? mint : Color.FromArgb(27, 48, 55);
            button.ForeColor = primary ? ink : ForeColor;
            button.Font = new Font("Segoe UI Semibold", primary ? 12 : 10);
        }

        void RefreshPlayLabel()
        {
            bool installed = false;
            try { installed = File.Exists(Path.Combine(installPath.Text, "current.txt")) || Directory.Exists(Path.Combine(installPath.Text, "playtest-2026-12-18")); } catch { }
            play.Text = installed ? "Play" : "Install & play";
            openFolder.Enabled = Directory.Exists(installPath.Text);
            string build = installed ? PackageCredits.Installed(installPath.Text) : null;
            credits.Enabled = build != null;
            version.ShowBuild(build, false);
        }

        static void CreateShortcut(string shortcut, string executable)
        {
            dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            dynamic link = shell.CreateShortcut(shortcut);
            link.TargetPath = executable;
            link.WorkingDirectory = Path.GetDirectoryName(executable);
            link.Description = "Rush & Revenue Online";
            link.Save();
        }

        void InstallShell(string destination)
        {
            string executable = Path.Combine(destination, "RRO-Launcher.exe");
            if (!String.Equals(executable, Application.ExecutablePath, StringComparison.OrdinalIgnoreCase))
                File.Copy(Application.ExecutablePath, executable, true);
            CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), "Rush & Revenue Online.lnk"), executable);
            if (desktopShortcut.Checked) CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "Rush & Revenue Online.lnk"), executable);
        }

        async Task CheckShell()
        {
            try
            {
                string update = await Task.Run(() => ShellUpdate.FindNewShell());
                if (update != null)
                {
                    Process.Start(new ProcessStartInfo(update) { UseShellExecute = true });
                    Close();
                    return;
                }
                status.Text = "Ready to play. Updates install automatically.";
            }
            catch { status.Text = "Launcher update unavailable. You can still start the game."; }
            progress.Style = ProgressBarStyle.Blocks;
            play.Enabled = true;
            RefreshPlayLabel();
        }

        void Browse(object sender, EventArgs e)
        {
            using (var dialog = new FolderBrowserDialog { Description = "Choose the Rush & Revenue installation folder", SelectedPath = Directory.Exists(installPath.Text) ? installPath.Text : Program.DefaultGameDirectory, ShowNewFolderButton = true })
                if (dialog.ShowDialog(this) == DialogResult.OK) installPath.Text = dialog.SelectedPath;
        }

        async void Play(object sender, EventArgs e)
        {
            if (busy) return;
            string destination;
            try
            {
                if (String.IsNullOrWhiteSpace(installPath.Text) || !Path.IsPathRooted(installPath.Text)) throw new IOException("Choose an absolute installation folder.");
                destination = Path.GetFullPath(installPath.Text.Trim());
                Directory.CreateDirectory(destination);
                Directory.CreateDirectory(Program.AppDirectory);
                File.WriteAllText(settings, destination, Encoding.UTF8);
                InstallShell(destination);
            }
            catch (Exception error) { MessageBox.Show(this, error.Message, "Installation folder", MessageBoxButtons.OK, MessageBoxIcon.Warning); return; }
            busy = true;
            play.Enabled = browse.Enabled = installPath.Enabled = false;
            progress.Style = ProgressBarStyle.Marquee;
            status.Text = "Checking for game updates…";
            try
            {
                int code = await Task.Run(() => RunGame(destination));
                status.Text = code == 0 ? "Ready to play again." : "Game could not start. Check the details below.";
                if (code != 0) MessageBox.Show(this, lastOutput ?? "The game launcher exited with an error.", "Rush & Revenue Online", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            catch (Exception error) { status.Text = "Unable to start the game."; MessageBox.Show(this, error.Message, Text, MessageBoxButtons.OK, MessageBoxIcon.Warning); }
            finally { busy = false; play.Enabled = browse.Enabled = installPath.Enabled = true; progress.Style = ProgressBarStyle.Blocks; RefreshPlayLabel(); }
        }

        string lastOutput;
        int RunGame(string destination)
        {
            var info = Program.StartupProcess(destination);
            lastOutput = null;
            using (var process = new Process { StartInfo = info })
            {
                process.OutputDataReceived += (sender, e) => ShowOutput(e.Data);
                process.ErrorDataReceived += (sender, e) => ShowOutput(e.Data);
                process.Start();
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                process.WaitForExit();
                return process.ExitCode;
            }
        }

        void ShowOutput(string message)
        {
            if (String.IsNullOrWhiteSpace(message)) return;
            lastOutput = message;
            if (IsDisposed || !IsHandleCreated) return;
            try { BeginInvoke((Action)(() => {
                if (IsDisposed) return;
                status.Text = message.Trim();
                if (message.Contains("Launching Rush")) {
                    progress.Style = ProgressBarStyle.Blocks;
                    version.ShowBuild(PackageCredits.Installed(installPath.Text), true);
                }
            })); }
            catch (InvalidOperationException) { }
        }
    }
}
