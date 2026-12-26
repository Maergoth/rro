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
                if (!ServerForm.RemoteSelfTest()) return 1;
                var roster = new JavaScriptSerializer().Deserialize<Dictionary<string,object>>("{\"players\":[{\"id\":\"test\"}]}");
                if(ServerForm.PlayerRows(roster["players"]).Single()["id"].ToString()!="test")return 1;
#endif
                return Resource("bootstrap.ps1").Contains("Get-VerifiedStartup") && Resource("startup.ps1").Contains("Start-" + Kind) && metadata["digest"].Length == 64 ? 0 : 1;
            }
            bool settingsOnly = args.Contains("--settings") || (Control.ModifierKeys & Keys.Shift) != 0;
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
#if SERVER
            if (args.Length > 0 && args[0] == "--server-update") {
                using (var replacement = new ServerForm()) {
                    if (!replacement.ReceiveUpdate(args)) return 1;
                    Application.Run(replacement);
                }
                return 0;
            }
#endif
            Application.Run(CreateForm(false, settingsOnly));
            return 0;
        }

        static Form CreateForm(bool preview = false, bool settingsOnly = false)
        {
#if SERVER
            return new ServerForm();
#else
            return new LauncherForm(preview, settingsOnly);
#endif
        }

        internal static ProcessStartInfo StartupProcess(string destination)
        {
            string bootstrap = Resource("bootstrap.ps1");
            string startup = Resource("startup.ps1");
            var metadata = new JavaScriptSerializer().Deserialize<Dictionary<string, string>>(Resource("metadata.json"));
            // DirectoryInfo.FullName expands short profile aliases during cleanup.
            // Use that same absolute path so we never prune the scripts just written.
            string scripts = Path.GetFullPath(Path.Combine(AppDirectory, "scripts", Hash(Encoding.UTF8.GetBytes(bootstrap + startup))));
            Directory.CreateDirectory(scripts);
            string bootstrapFile = Path.Combine(scripts, "bootstrap.ps1");
            string startupFile = Path.Combine(scripts, "startup.ps1");
            File.WriteAllText(bootstrapFile, bootstrap, new UTF8Encoding(false));
            File.WriteAllText(startupFile, startup, new UTF8Encoding(false));
            ShellUpdate.TrimCache(scripts);
            string command = "$ProgressPreference='SilentlyContinue'; $ErrorActionPreference='Stop'; & ([scriptblock]::Create([IO.File]::ReadAllText($env:RRO_BOOTSTRAP_FILE))) ([IO.File]::ReadAllText($env:RRO_FALLBACK_FILE))";
            command += ShellUpdate.StartupArgument(destination);
            var info = new ProcessStartInfo("powershell.exe", "-NoProfile -NonInteractive -OutputFormat Text -EncodedCommand " + Convert.ToBase64String(Encoding.Unicode.GetBytes(command)))
            { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true };
            info.EnvironmentVariables["RRO_KIND"] = Kind;
            info.EnvironmentVariables["RRO_GUI_LAUNCHER"] = "1";
            info.EnvironmentVariables.Remove("RRO_FULL_SCAN");
            info.EnvironmentVariables.Remove("RRO_WAIT_FOR_PLAY");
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
            request.AutomaticDecompression = DecompressionMethods.GZip | DecompressionMethods.Deflate;
            request.CachePolicy = new System.Net.Cache.RequestCachePolicy(System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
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

        sealed class Release
        {
            readonly Dictionary<string, object> data;
            readonly List<Dictionary<string, object>> assets;
            internal Release(Dictionary<string, object> release)
            {
                // Do not retain full descriptions, author profiles and unrelated
                // assets in a launcher window that may sit idle for hours.
                data = Fields(release, "id", "tag_name", "draft", "published_at");
                var names = new[] { "RRO-Client-Windows.zip", "RRO-Server-Windows.zip", "RRO-" + Program.Kind + ".exe",
                    "RRO-" + Program.Kind + "-Windows.index.gz", "RRO-Launcher.ps1" };
                assets = ((object[])release["assets"]).Cast<Dictionary<string, object>>()
                    .Where(a => names.Contains(Text(a, "name")) && Ready(a))
                    .Select(a => Fields(a, "name", "id", "size", "state", "digest", "browser_download_url")).ToList();
            }
            internal Dictionary<string, object> Asset(string name)
            {
                return assets.FirstOrDefault(a => Text(a, "name") == name);
            }
            static Dictionary<string, object> Fields(Dictionary<string, object> item, params string[] keys)
            {
                return keys.Where(item.ContainsKey).ToDictionary(k => k, k => item[k]);
            }
            internal object ForStartup()
            {
                data["assets"] = assets.Where(a => Text(a, "name") != "RRO-" + Program.Kind + ".exe").ToArray();
                return data;
            }
        }

        // Only the first start following a successful online check can consume
        // its result. A later Play or server restart always checks again.
        static Tuple<Stopwatch, List<Release>> pending;

        static Release PriorRelease(string root, List<Release> history)
        {
            try {
                var pointer = new FileInfo(Path.Combine(root, "current.txt"));
                if (!pointer.Exists || Linked(pointer) || pointer.Length > 128) return null;
                string active = File.ReadAllText(pointer.FullName).Trim();
                foreach (var release in history.Skip(1)) {
                    var zip = release.Asset("RRO-" + Program.Kind + "-Windows.zip");
                    if (String.Equals(active, "build-" + Text(zip, "id") + "-" + Text(zip, "digest").Substring(7, 16),
                                      StringComparison.OrdinalIgnoreCase)) return release;
                }
            } catch (IOException) { } catch (UnauthorizedAccessException) { }
            return null;
        }

        internal static string StartupArgument(string destination)
        {
            var snapshot = System.Threading.Interlocked.Exchange(ref pending, null);
            if (snapshot == null || snapshot.Item1.Elapsed.TotalSeconds > 60) return "";
            var history = snapshot.Item2;
            var startup = history.FirstOrDefault(r => r.Asset("RRO-Launcher.ps1") != null);
            var previous = PriorRelease(destination, history);
            var rows = new[] { history[0], startup, previous }.Where(r => r != null).Distinct().Select(r => r.ForStartup()).ToArray();
            // No writable sidecar or inherited environment variable is trusted
            // as release metadata. Never splice raw GitHub text into PowerShell.
            string json = new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 }.Serialize(rows);
            string data = Convert.ToBase64String(Encoding.UTF8.GetBytes(json));
            // EncodedCommand base64-encodes the whole command again as UTF-16.
            // Stay below Windows' 32767-character limit even for oversized URLs.
            if (data.Length > 10000) return "";
            return " ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('" + data + "')))";
        }

        internal static string FindNewShell()
        {
            System.Threading.Interlocked.Exchange(ref pending, null);
            var serializer = new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 };
            var releases = (object[])serializer.DeserializeObject(Encoding.UTF8.GetString(Get("https://api.github.com/repos/Maergoth/rro/releases?per_page=100", 8 * 1024 * 1024)));
            var history = releases.Cast<Dictionary<string, object>>()
                .Where(r => !Convert.ToBoolean(r["draft"]) && !String.IsNullOrEmpty(Text(r, "published_at")))
                .OrderByDescending(r => Text(r, "published_at"))
                .Select(r => new Release(r))
                .Where(r => r.Asset("RRO-Client-Windows.zip") != null && r.Asset("RRO-Server-Windows.zip") != null).ToList();
            foreach (var release in history)
            {
                var app = release.Asset("RRO-" + Program.Kind + ".exe");
                if (app == null) continue;
                string digest = Text(app, "digest").Substring(7);
                if (Program.Hash(File.ReadAllBytes(Application.ExecutablePath)) == digest) break;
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
            if (history.Count > 0) System.Threading.Interlocked.Exchange(ref pending, Tuple.Create(Stopwatch.StartNew(), history));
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
        readonly Button cancelLaunch;
        readonly Timer launchTimer = new Timer { Interval = 100 };
        readonly Stopwatch countdown = new Stopwatch();
        const int LaunchDelayMs = 5000;
        readonly Button scan = new Button();
        readonly Button openFolder = new Button();
        readonly Button credits = new Button();
        readonly CheckBox autoPlay = new CheckBox();
        readonly CheckBox desktopShortcut = new CheckBox();
        readonly Label status = new Label();
        readonly VersionLabel version = new VersionLabel();
        readonly ProgressBar progress = new ProgressBar();
        readonly string settings = Path.Combine(Program.AppDirectory, "install-path.txt");
        readonly string autoPlayFile = Path.Combine(Program.AppDirectory, "auto-play.txt");
        readonly bool settingsOnly;
        readonly string savedPath;
        readonly string initialTag = new JavaScriptSerializer().Deserialize<Dictionary<string, string>>(Program.Resource("metadata.json"))["tag"];
        readonly Color mint = Color.FromArgb(120, 201, 171);
        readonly Color ink = Color.FromArgb(13, 29, 35);
        bool checking = true, busy, running, closing, closeAfterPlay;
        Task automaticSession;
        StreamWriter readyInput;
        int attempt;

        public LauncherForm(bool preview = false, bool settingsOnly = false)
        {
            this.settingsOnly = settingsOnly;
            Text = settingsOnly ? "Rush & Revenue Online Settings" : "Rush & Revenue Online";
            StartPosition = FormStartPosition.CenterScreen;
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            ClientSize = new Size(610, 402);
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
                try {
                    savedPath = Destination(File.ReadAllText(settings));
                    installPath.Text = savedPath;
                } catch (Exception) { /* Ask for a folder again if the last path is unreadable. */ }
            }
            StyleButton(browse, "Browse…", 481, 149, 97, 31, false);
            browse.Click += Browse;
            StyleButton(openFolder, "Open folder", 32, 195, 120, 30, false);
            StyleButton(credits, "Credits", 164, 195, 97, 30, false);
            credits.Click += (sender, e) => { StopCountdown(); PackageCredits.Browse(this, installPath.Text); };
            openFolder.Click += (sender, e) => {
                StopCountdown();
                if (Directory.Exists(installPath.Text)) Process.Start("explorer.exe", "\"" + installPath.Text + "\"");
            };
            StyleButton(scan, "Full file scan", 430, 195, 148, 30, false);
            scan.Click += async (sender, e) => await SelectAction(true);
            autoPlay.Text = "Launch automatically on open";
            autoPlay.AutoSize = true;
            autoPlay.Location = new Point(32, 241);
            autoPlay.Checked = true;
            if (!preview && File.Exists(autoPlayFile)) {
                try { autoPlay.Checked = File.ReadAllText(autoPlayFile).Trim() == "1"; }
                catch (IOException) { autoPlay.Checked = false; }
                catch (UnauthorizedAccessException) { autoPlay.Checked = false; }
            }
            autoPlay.Click += SaveAutoPlay;
            desktopShortcut.Text = "Create desktop shortcut";
            desktopShortcut.AutoSize = true;
            desktopShortcut.Checked = true;
            desktopShortcut.Location = new Point(391, 241);
            var hint = new Label { Text = "Hold Shift when opening the launcher for settings and repairs.", AutoSize = true, Location = new Point(32, 271), ForeColor = mint };
            status.SetBounds(32, 311, 374, 45);
            status.UseMnemonic = false;
            status.AutoEllipsis = true;
            status.Text = "Checking for launcher updates…";
            status.ForeColor = Color.FromArgb(180, 199, 200);
            progress.SetBounds(32, 363, 374, 7);
            progress.Style = ProgressBarStyle.Marquee;
            StyleButton(play, "Install & play", 430, 311, 148, 59, true);
            play.Click += async (sender, e) => await SelectAction(false);
            Disposed += (sender, e) => { AnswerUpdater(false); launchTimer.Dispose(); };
            Controls.AddRange(new Control[] { header, subtitle, divider, location, installPath, browse, openFolder, desktopShortcut, credits, scan, autoPlay, hint, status, progress, play });
            if (preview) {
                scan.Enabled = credits.Enabled = openFolder.Enabled = false;
                progress.Style = ProgressBarStyle.Blocks;
                status.Text = "Choose an installation folder to get started.";
            } else {
                cancelLaunch = new Button { Visible = false };
                StyleButton(cancelLaunch, "Cancel", 294, 317, 112, 36, false);
                cancelLaunch.Click += (sender, e) => StopCountdown();
                Controls.Add(cancelLaunch);
                launchTimer.Tick += CountdownTick;
                UpdateControls();
                Shown += async (sender, e) => await CheckShell();
                installPath.MouseDown += (sender, e) => StopCountdown();
                installPath.TextChanged += (sender, e) => { StopCountdown(); UpdateControls(); };
                desktopShortcut.CheckedChanged += (sender, e) => StopCountdown();
                FormClosing += ClosingLauncher;
            }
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
            // WinForms otherwise paints disabled flat buttons black on dark teal.
            if (!primary) button.Paint += (sender, e) => {
                if (button.Enabled) return;
                var bounds = Rectangle.Inflate(button.ClientRectangle, -1, -1);
                using (var background = new SolidBrush(button.BackColor)) e.Graphics.FillRectangle(background, bounds);
                TextRenderer.DrawText(e.Graphics, button.Text, button.Font, bounds, Color.FromArgb(143, 167, 169),
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine | TextFormatFlags.NoPrefix);
            };
        }

        static string Destination(string path)
        {
            path = path.Trim();
            if (String.IsNullOrEmpty(path) || Path.GetPathRoot(path).Length < 3)
                throw new IOException("Choose an absolute installation folder.");
            return Path.GetFullPath(path);
        }

        void SaveAutoPlay(object sender, EventArgs e)
        {
            StopCountdown();
            try {
                Directory.CreateDirectory(Program.AppDirectory);
                File.WriteAllText(autoPlayFile, autoPlay.Checked ? "1" : "0");
                status.Text = autoPlay.Checked ? "The game will start automatically on the next launch." : "The launcher will wait for you to press Play.";
            } catch (Exception error) {
                autoPlay.Checked = !autoPlay.Checked;
                status.Text = "Could not save automatic launch. " + error.Message;
            }
        }

        // Match the updater's inexpensive Test-Install check. Leave damaged
        // installs available for a scan, without starting them automatically.
        static bool Complete(string build)
        {
            if (!Directory.Exists(build) || (File.GetAttributes(build) & FileAttributes.ReparsePoint) != 0) return false;
            foreach (string name in new[] { "installed.ok", "godot.exe", @"game\project.godot" }) {
                string path = Path.Combine(build, name);
                if (!File.Exists(path) || (File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0) return false;
            }
            return true;
        }

        string InstalledBuild(string root, out bool canRepair)
        {
            canRepair = false;
            if (!Directory.Exists(root)) return null;
            try {
                string pointer = Path.Combine(root, "current.txt");
                canRepair = File.Exists(pointer);
                if (canRepair) {
                    string tag = File.ReadAllText(pointer).Trim();
                    if (System.Text.RegularExpressions.Regex.IsMatch(tag, @"^[a-zA-Z0-9_-]+$")) {
                        string build = Path.Combine(root, tag);
                        if (Complete(build)) return build;
                    }
                }
                string initial = Path.Combine(root, initialTag);
                canRepair |= Directory.Exists(initial) || Directory.Exists(Path.Combine(root, "playtest-2026-12-18"));
                if (Complete(initial)) return initial;
            } catch (IOException) { } catch (UnauthorizedAccessException) { }
              catch (ArgumentException) { } catch (NotSupportedException) { }
            return null;
        }

        void UpdateControls()
        {
            bool ready = !checking && (!busy || readyInput != null);
            play.Enabled = browse.Enabled = installPath.Enabled = autoPlay.Enabled = desktopShortcut.Enabled = ready;
            bool canRepair;
            string build = InstalledBuild(installPath.Text, out canRepair);
            play.Text = build == null ? "Install & play" : "Play";
            scan.Enabled = ready && canRepair;
            openFolder.Enabled = ready && Directory.Exists(installPath.Text);
            credits.Enabled = ready && canRepair && PackageCredits.Installed(installPath.Text) != null;
            version.ShowBuild(build, running);
        }

        static void CreateShortcut(string shortcut, string executable, string arguments = "")
        {
            dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            dynamic link = shell.CreateShortcut(shortcut);
            if (File.Exists(shortcut) && String.Equals((string)link.TargetPath, executable, StringComparison.OrdinalIgnoreCase) &&
                (string)link.Arguments == arguments) return;
            link.TargetPath = executable;
            link.WorkingDirectory = Path.GetDirectoryName(executable);
            link.Description = arguments == "--settings" ? "Rush & Revenue Online Settings" : "Rush & Revenue Online";
            link.Arguments = arguments;
            link.Save();
        }

        void InstallShell(string destination, bool manual)
        {
            string executable = Path.Combine(destination, "RRO-Launcher.exe");
            if (!String.Equals(executable, Application.ExecutablePath, StringComparison.OrdinalIgnoreCase) &&
                (!File.Exists(executable) || Program.Hash(File.ReadAllBytes(executable)) != Program.Hash(File.ReadAllBytes(Application.ExecutablePath))))
            {
                string staged = Path.Combine(destination, Guid.NewGuid().ToString("N") + ".tmp");
                File.Copy(Application.ExecutablePath, staged);
                try {
                    if (File.Exists(executable)) File.Replace(staged, executable, null);
                    else File.Move(staged, executable);
                } finally { if (File.Exists(staged)) File.Delete(staged); }
            }

            string menu = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            string options = Path.Combine(menu, "Rush & Revenue Online Settings.lnk");
            // Existing players already have a normal shortcut. Add the new
            // one only once, and leave their desktop alone on automatic starts.
            if (manual || !File.Exists(options)) CreateShortcut(options, executable, "--settings");
            if (!manual) return;
            CreateShortcut(Path.Combine(menu, "Rush & Revenue Online.lnk"), executable);
            if (desktopShortcut.Checked) CreateShortcut(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), "Rush & Revenue Online.lnk"), executable);
        }

        async Task CheckShell()
        {
            try
            {
                string update = await Task.Run(() => ShellUpdate.FindNewShell());
                if (closing || IsDisposed) return;
                if (update != null)
                {
                    Process.Start(new ProcessStartInfo(update, settingsOnly ? "--settings" : "") { UseShellExecute = true });
                    Close();
                    return;
                }
                status.Text = savedPath == null ? "Choose an installation folder to get started." :
                    "Full file scan checks and repairs installed files without starting the game.";
            }
            catch {
                if (closing || IsDisposed) return;
                status.Text = "Launcher update unavailable. You can still start the game.";
            }

            checking = false;
            progress.Style = ProgressBarStyle.Blocks;
            UpdateControls();
            bool canRepair;
            if (savedPath != null && InstalledBuild(savedPath, out canRepair) != null) {
                try { InstallShell(savedPath, false); }
                catch (Exception) { status.Text = "Settings shortcut unavailable. Hold Shift to open settings."; }
                if (!settingsOnly && autoPlay.Checked) {
                    automaticSession = StartClient(false, true);
                    await automaticSession;
                }
            }
        }

        void BeginCountdown(StreamWriter input)
        {
            readyInput = input;
            UpdateControls();
            progress.Style = ProgressBarStyle.Blocks;
            cancelLaunch.Visible = true;
            CancelButton = cancelLaunch;
            status.Width = cancelLaunch.Left - status.Left - 10;
            ShowCountdown(LaunchDelayMs);
            countdown.Restart();
            launchTimer.Start();
        }

        void ShowCountdown(int remainingMs)
        {
            int seconds = (remainingMs + 999) / 1000;
            status.Text = "Starting in " + seconds + (seconds == 1 ? " second" : " seconds") +
                Environment.NewLine + "Press Play to start now.";
            progress.Value = remainingMs * 100 / LaunchDelayMs;
        }

        void StopCountdown()
        {
            if (!launchTimer.Enabled) return;
            launchTimer.Stop();
            countdown.Reset();
            CancelButton = null;
            cancelLaunch.Visible = false;
            status.Width = progress.Width;
            status.Text = "Automatic start canceled. Press Play when ready.";
            progress.Value = 0;
        }

        void CountdownTick(object sender, EventArgs e)
        {
            if (!launchTimer.Enabled || closing || IsDisposed) return;
            long remaining = LaunchDelayMs - countdown.ElapsedMilliseconds;
            if (remaining > 0) { ShowCountdown((int)remaining); return; }
            bool canRepair;
            if (!autoPlay.Checked || InstalledBuild(savedPath, out canRepair) == null) {
                StopCountdown();
                UpdateControls();
                return;
            }
            PlayPrepared();
        }

        // The updater keeps the installation lock and rollback journal until
        // this same process starts the game or is explicitly dismissed.
        void AnswerUpdater(bool launch)
        {
            var input = readyInput;
            if (input == null) return;
            readyInput = null;
            try { input.WriteLine(launch ? "PLAY" : "CANCEL"); }
            catch (IOException) { } // An exited updater reports through RunUpdater.
            catch (ObjectDisposedException) { }
        }

        void PlayPrepared()
        {
            closeAfterPlay = launchTimer.Enabled;
            StopCountdown();
            AnswerUpdater(true);
            UpdateControls();
            status.Text = "Launching Rush & Revenue Online…";
        }

        async Task SelectAction(bool scanOnly)
        {
            if (readyInput != null) {
                if (!scanOnly && String.Equals(installPath.Text, savedPath, StringComparison.OrdinalIgnoreCase)) {
                    if (!launchTimer.Enabled) {
                        try { SaveInstallation(savedPath); }
                        catch (Exception error) { status.Text = "Unable to launch. " + error.Message; return; }
                    }
                    PlayPrepared();
                    return;
                }
                // Scanning or choosing a different installation replaces the
                // prepared session. Wait for its lock before starting another.
                StopCountdown();
                AnswerUpdater(false);
                UpdateControls();
                status.Text = "Closing the previous update…";
                await automaticSession;
            }
            await StartClient(scanOnly, false);
        }

        void ClosingLauncher(object sender, FormClosingEventArgs e)
        {
            if (busy && readyInput == null && !running && e.CloseReason == CloseReason.UserClosing) {
                e.Cancel = true;
                status.Text = "Please wait for the update or scan to finish before closing.";
                return;
            }
            StopCountdown();
            closing = true;
            AnswerUpdater(false);
        }

        void Browse(object sender, EventArgs e)
        {
            StopCountdown();
            using (var dialog = new FolderBrowserDialog { Description = "Choose the Rush & Revenue installation folder", SelectedPath = Directory.Exists(installPath.Text) ? installPath.Text : Program.DefaultGameDirectory, ShowNewFolderButton = true })
                if (dialog.ShowDialog(this) == DialogResult.OK) installPath.Text = dialog.SelectedPath;
        }

        void SaveInstallation(string destination)
        {
            Directory.CreateDirectory(destination);
            Directory.CreateDirectory(Program.AppDirectory);
            InstallShell(destination, true);
            File.WriteAllText(settings, destination, Encoding.UTF8);
        }

        async Task StartClient(bool scanOnly, bool automatic)
        {
            if (checking || busy || closing || IsDisposed) return;
            StopCountdown();
            busy = true;
            closeAfterPlay = false;
            int current = ++attempt;
            UpdateControls();
            progress.Style = ProgressBarStyle.Marquee;
            status.Text = scanOnly ? "Scanning installed files…" : "Checking for game updates…";
            bool success = false;
            try
            {
                string destination = Destination(installPath.Text);
                if (!scanOnly && !automatic) SaveInstallation(destination);
                string error = await Task.Run(() => RunUpdater(destination, scanOnly, automatic, current));
                if (closing || IsDisposed) return;
                StopCountdown();
                success = error == null;
                if (success) status.Text = scanOnly ? "Full file scan complete. Ready to play." : "Ready to play again.";
                else status.Text = (scanOnly ? "File scan failed. " : "Game stopped with an error. ") + error;
            }
            catch (Exception error) {
                if (!closing && !IsDisposed) status.Text = (scanOnly ? "File scan failed. " : "Unable to launch. ") + error.Message;
            }
            finally {
                readyInput = null;
                busy = running = false;
                if (!closing && !IsDisposed) {
                    progress.Style = ProgressBarStyle.Blocks;
                    version.ShowBuild(null, false);
                    UpdateControls();
                }
            }
            if (success && closeAfterPlay && !closing) Close();
        }

        // Windows PowerShell duplicates Write-Host messages on its XML error
        // stream. Only surface the first error, without the host metadata.
        static string ErrorMessage(string line)
        {
            if (String.IsNullOrWhiteSpace(line) || line == "#< CLIXML") return null;
            if (!line.StartsWith("<Objs ", StringComparison.Ordinal)) return line.Trim();
            var match = System.Text.RegularExpressions.Regex.Match(line, "<S S=\"Error\">([^<]+)</S>");
            if (!match.Success) return null;
            return WebUtility.HtmlDecode(match.Groups[1].Value.Replace("_x000D_", "").Replace("_x000A_", " ")).Trim();
        }

        string RunUpdater(string destination, bool scanOnly, bool automatic, int current)
        {
            var info = Program.StartupProcess(destination);
            if (scanOnly) info.EnvironmentVariables["RRO_FULL_SCAN"] = "1";
            if (automatic) {
                info.RedirectStandardInput = true;
                info.EnvironmentVariables["RRO_WAIT_FOR_PLAY"] = "1";
            }
            string failure = null;
            using (var process = new Process { StartInfo = info })
            {
                process.OutputDataReceived += (sender, e) => ShowOutput(e.Data, scanOnly, current, automatic ? process.StandardInput : null);
                process.ErrorDataReceived += (sender, e) => { if (failure == null) failure = ErrorMessage(e.Data); };
                process.Start();
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                process.WaitForExit();
                return process.ExitCode == 0 ? null : failure ?? "Check the installation folder and try again.";
            }
        }

        void ShowOutput(string message, bool scanOnly, int current, StreamWriter input)
        {
            if (String.IsNullOrWhiteSpace(message) || IsDisposed || !IsHandleCreated) return;
            try { BeginInvoke((Action)(() => {
                if (closing || IsDisposed || !busy || attempt != current) return;
                if (input != null && message == "RRO_CLIENT_READY") {
                    BeginCountdown(input);
                    return;
                }
                status.Text = message.Trim();
                if (!scanOnly && !running && message.StartsWith("Launching Rush & Revenue Online", StringComparison.Ordinal)) {
                    running = true;
                    progress.Style = ProgressBarStyle.Blocks;
                    bool canRepair;
                    version.ShowBuild(InstalledBuild(installPath.Text, out canRepair), true);
                }
            })); }
            catch (InvalidOperationException) { }
        }
    }
}
