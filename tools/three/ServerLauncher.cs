using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Net;
using System.Text;
using System.Threading.Tasks;
using EventWaitHandle = System.Threading.EventWaitHandle;
using EventResetMode = System.Threading.EventResetMode;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace RushRevenueLauncher
{
    sealed partial class ServerForm : Form
    {
        readonly string root = Program.DefaultGameDirectory;
        readonly Color mint = Color.FromArgb(120, 201, 171);
        readonly Color panel = Color.FromArgb(24, 48, 63);
        readonly Label status = new Label(), metrics = new Label(), notice = new Label();
        readonly VersionLabel version = new VersionLabel();
        readonly TextBox address = new TextBox(), log = new TextBox();
        readonly ComboBox logType = new ComboBox();
        readonly ListView players = new ListView();
        readonly ContextMenuStrip playerMenu = new ContextMenuStrip();
        Dictionary<string,object> menuPlayer;
        readonly ComboBox playerScope = new ComboBox();
        readonly TextBox playerSearch = new TextBox();
        readonly Label pageLabel = new Label();
        readonly Button start, stop, restart, cancelRestart, announce, grant, skills, bringCar, respawn, kick, ban, unban, previousPage, nextPage, search, credits;
        readonly ServerPerformance performance = new ServerPerformance();
        readonly Timer timer = new Timer();
        readonly JavaScriptSerializer json = new JavaScriptSerializer();
        Process launcher;
        bool busy, polling, allowedClose;
        string startupLog = "", lastLog = "";
        int refreshCount;
        int accountPage;
        bool hasMore, refreshAccounts=true;
        bool restartPending;
        DateTime restartDeadline;
        int restartGeneration;

        public ServerForm()
        {
            Text = "Rush & Revenue Online — Server";
            ClientSize = new Size(1000, 720); MinimumSize = new Size(1016, 600);
            StartPosition = FormStartPosition.Manual;
            BackColor = Color.FromArgb(12, 29, 42); ForeColor = Color.WhiteSmoke;
            Font = new Font("Segoe UI", 10f);
            LabelAt("RUSH & REVENUE  /  SERVER", 24, 17, 468, 38, 19, mint);
            version.SetBounds(492, 10, 357, 48);
            Controls.Add(version);
            credits = ButtonAt("Credits", 865, 17, 111, () => { PackageCredits.Browse(this, root); return Task.FromResult(0); });
            status = LabelAt("Checking server…", 24, 62, 930, 30, 13, Color.WhiteSmoke);
            start = ButtonAt("Start", 24, 100, 122, async () => await StartWorld());
            stop = ButtonAt("Stop", 156, 100, 122, async () => await StopWorld());
            restart = ButtonAt("Restart", 288, 100, 122, ScheduleRestart);
            cancelRestart = ButtonAt("Cancel restart",420,100,122,CancelRestart);
            announce = ButtonAt("Announce",552,100,122,Announce);
            ButtonAt("Remote", 678, 100, 69, ConfigureRemote);
            ButtonAt("Open logs", 750, 100, 105, () => { OpenLogs(); return Task.FromResult(0); });
            ButtonAt("World files", 865, 100, 111, () => { OpenFolder(Path.Combine(root, "world")); return Task.FromResult(0); });
            LabelAt("PUBLIC ADDRESS", 24, 150, 150, 24, 9, mint);
            address.SetBounds(24, 177, 825, 30); address.ReadOnly = true; address.BackColor = panel; address.ForeColor = Color.WhiteSmoke; Controls.Add(address);
            ButtonAt("Copy", 865, 175, 111, () => { if (address.Text.StartsWith("https://")) Clipboard.SetText(address.Text); return Task.FromResult(0); });
            metrics = LabelAt("Waiting for a performance sample…", 24, 219, 952, 42, 11, Color.WhiteSmoke); metrics.BackColor = panel; metrics.Padding = new Padding(12, 8, 12, 8);
            var tabs = new TabControl { Location = new Point(24, 270), Size = new Size(952, 396), Anchor = AnchorStyles.Top | AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right };
            var playerTab = new TabPage(" Players & accounts ") { BackColor = panel, UseVisualStyleBackColor = false };
            var performanceTab = new TabPage(" Performance ") { BackColor = panel, UseVisualStyleBackColor = false };
            var logTab = new TabPage(" Live logs ") { BackColor = panel, UseVisualStyleBackColor = false };
            tabs.TabPages.Add(playerTab); tabs.TabPages.Add(performanceTab); tabs.TabPages.Add(logTab); Controls.Add(tabs);
            performance.Dock=DockStyle.Fill; performanceTab.Controls.Add(performance);
            // A tab page keeps its 200x100 default size until the tab control's window exists, so a control
            // anchored to a page's right or bottom edge is pushed off the page once the page grows to full size.
            // Dock each row instead; docking is recomputed from the page's real size on every layout.
            var playerList = new Panel { Dock = DockStyle.Fill, Padding = new Padding(8, 0, 8, 0) };
            var playerFilters = new Panel { Dock = DockStyle.Top, Height = 43 };
            var playerActions = new Panel { Dock = DockStyle.Bottom, Height = 79 };
            playerTab.Controls.Add(playerList); playerTab.Controls.Add(playerFilters); playerTab.Controls.Add(playerActions); playerList.BringToFront();
            playerScope.Items.AddRange(new object[]{"Connected players","All accounts"}); playerScope.DropDownStyle=ComboBoxStyle.DropDownList; playerScope.SelectedIndex=0;
            playerScope.SetBounds(8,8,190,28); playerFilters.Controls.Add(playerScope);
            playerSearch.SetBounds(208,8,300,28); playerFilters.Controls.Add(playerSearch);
            search=MakeButton("Search / refresh"); search.SetBounds(520,6,138,30); playerFilters.Controls.Add(search);
            previousPage=MakeButton("‹"); previousPage.SetBounds(670,6,48,30); playerFilters.Controls.Add(previousPage);
            pageLabel.SetBounds(728,10,92,24); pageLabel.ForeColor=Color.WhiteSmoke; pageLabel.TextAlign=ContentAlignment.MiddleCenter; playerFilters.Controls.Add(pageLabel);
            nextPage=MakeButton("›"); nextPage.SetBounds(830,6,48,30); playerFilters.Controls.Add(nextPage);
            playerScope.SelectedIndexChanged+=async(s,e)=>{accountPage=0;refreshAccounts=true;await RefreshPanel();};
            search.Click+=async(s,e)=>{accountPage=0;refreshAccounts=true;await RefreshPanel();};
            playerSearch.KeyDown+=async(s,e)=>{if(e.KeyCode==Keys.Enter){e.SuppressKeyPress=true;accountPage=0;refreshAccounts=true;await RefreshPanel();}};
            previousPage.Click+=async(s,e)=>{if(accountPage>0){accountPage--;refreshAccounts=true;await RefreshPanel();}};
            nextPage.Click+=async(s,e)=>{if(hasMore){accountPage++;refreshAccounts=true;await RefreshPanel();}};
            players.Dock = DockStyle.Fill;
            players.View = View.Details; players.FullRowSelect = true; players.MultiSelect = false; players.HideSelection = false;
            players.BackColor = Color.FromArgb(19, 39, 53); players.ForeColor = Color.WhiteSmoke;
            players.ShowItemToolTips=true;
            foreach (var c in new[] { "Character", "Account", "Location / status", "Cash", "Skill points", "Last seen" }) players.Columns.Add(c, c == "Location / status" ? 290 : c == "Character" || c == "Account" ? 150 : 105);
            playerList.Controls.Add(players);
            var playerHint = new Label { Text = "Select a player, then choose an action below. Right-click or double-click a player for the same actions.", ForeColor = Color.FromArgb(170, 196, 206), Font = new Font("Segoe UI", 9f), AutoSize = true, Location = new Point(8, 7) };
            playerActions.Controls.Add(playerHint);
            grant = ActionButton(playerActions, "Grant money", 8, () => PlayerAction("money"));
            skills = ActionButton(playerActions, "Grant skill points", 152, () => PlayerAction("skills"));
            bringCar = ActionButton(playerActions, "Bring car", 296, () => PlayerAction("bring-car"), 102);
            respawn = ActionButton(playerActions, "Return home", 406, () => PlayerAction("respawn"), 124);
            kick = ActionButton(playerActions,"Kick account",538,()=>PlayerAction("kick"),120);
            ban = ActionButton(playerActions,"Ban account",666,()=>PlayerAction("ban"),120);
            unban = ActionButton(playerActions,"Unban account",794,()=>PlayerAction("unban"));
            players.SelectedIndexChanged += (s,e) => UpdateActions();
            playerMenu.Items.Add(MenuAction("Grant money…", grant, "money"));
            playerMenu.Items.Add(MenuAction("Grant skill points…", skills, "skills"));
            playerMenu.Items.Add(MenuAction("Bring car", bringCar, "bring-car"));
            playerMenu.Items.Add(MenuAction("Return home", respawn, "respawn"));
            playerMenu.Items.Add(new ToolStripSeparator());
            playerMenu.Items.Add(MenuAction("Kick account", kick, "kick"));
            playerMenu.Items.Add(MenuAction("Ban account…", ban, "ban"));
            playerMenu.Items.Add(MenuAction("Unban account", unban, "unban"));
            players.MouseUp += (s,e) => { if (e.Button == MouseButtons.Right) ShowPlayerMenu(players.HitTest(e.Location).Item, e.Location); };
            players.MouseDoubleClick += (s,e) => { if (e.Button == MouseButtons.Left) ShowPlayerMenu(players.HitTest(e.Location).Item, e.Location); };
            players.KeyDown += (s,e) => {
                if ((e.KeyCode != Keys.Enter && e.KeyCode != Keys.Apps) || players.SelectedItems.Count != 1) return;
                e.Handled = true; e.SuppressKeyPress = true;
                var item = players.SelectedItems[0];
                ShowPlayerMenu(item, new Point(item.Bounds.Left + 24, item.Bounds.Bottom));
            };
            logType.Items.AddRange(new object[] { "Server log", "Hitches", "Startup output" }); logType.SelectedIndex = 0; logType.DropDownStyle = ComboBoxStyle.DropDownList;
            var logBody = new Panel { Dock = DockStyle.Fill, Padding = new Padding(8, 0, 8, 4) };
            var logFilters = new Panel { Dock = DockStyle.Top, Height = 43 };
            logTab.Controls.Add(logBody); logTab.Controls.Add(logFilters); logBody.BringToFront();
            logType.SetBounds(8, 8, 210, 28); logFilters.Controls.Add(logType);
            logType.SelectedIndexChanged += (s,e) => { lastLog = ""; RefreshLog(Build()); };
            log.Multiline = true; log.ReadOnly = true; log.WordWrap = false; log.ScrollBars = ScrollBars.Both; log.Font = new Font("Consolas", 10f); log.BackColor = Color.FromArgb(19, 39, 53); log.ForeColor = Color.WhiteSmoke;
            log.Dock = DockStyle.Fill; logBody.Controls.Add(log);
            notice = LabelAt("", 24, 677, 950, 30, 10, mint); notice.Anchor = AnchorStyles.Bottom | AnchorStyles.Left | AnchorStyles.Right;
            timer.Interval = 2000; timer.Tick += async (s,e) => await RefreshPanel();
            Shown += async (s,e) => { timer.Start(); await OpenPanel(); };
            FormClosing += ClosingPanel;
            FormClosed += (s,e) => DisconnectRemote();
            UpdateActions();
            FitToScreen();
        }

        async Task OpenPanel()
        {
            await RefreshPanel();
            if(!receivedUpdate) await CheckUpdate();
            if(allowedClose) return;
            ResumeRemote();
            if(!Running(Build())) await StartWorld(true);
            else await RecoverScheduledRestart();
        }

        void FitToScreen()
        {
            // Small or scaled laptop screens can be shorter than the full panel.
            // Fit the work area; the player list and logs absorb the difference.
            Rectangle area = Screen.FromPoint(Cursor.Position).WorkingArea;
            Size = new Size(Math.Min(Width, area.Width), Math.Min(Height, area.Height));
            Location = new Point(area.Left + Math.Max(0, (area.Width - Width) / 2), area.Top + Math.Max(0, (area.Height - Height) / 2));
        }

        ToolStripMenuItem MenuAction(string text, Button button, string action)
        {
            var item = new ToolStripMenuItem(text) { Tag = button };
            item.Click += async (s,e) => { try { await PlayerAction(action, menuPlayer); } catch(Exception ex) { notice.Text = ex.Message; } };
            return item;
        }

        void ShowPlayerMenu(ListViewItem item, Point location)
        {
            if (item == null) return;
            if (!item.Selected) item.Selected = true;
            item.Focused = true;
            UpdateActions();
            menuPlayer = item.Tag as Dictionary<string,object>;
            foreach (ToolStripItem entry in playerMenu.Items) { var button = entry.Tag as Button; if (button != null) entry.Enabled = button.Enabled; }
            playerMenu.Show(players, location);
        }

        Label LabelAt(string text, int x, int y, int w, int h, int size, Color color)
        {
            var label = new Label { Text = text, ForeColor = color, Font = new Font("Segoe UI", size), AutoEllipsis = true, UseMnemonic = false };
            label.SetBounds(x,y,w,h); Controls.Add(label); return label;
        }
        Button ButtonAt(string text, int x, int y, int w, Func<Task> action)
        {
            var button = MakeButton(text); button.SetBounds(x,y,w,36); Controls.Add(button);
            button.Click += async (s,e) => { try { await action(); } catch(Exception ex) { notice.Text = ex.Message; } }; return button;
        }
        Button ActionButton(Control parent, string text, int x, Func<Task> action, int width = 136)
        {
            var b = MakeButton(text); b.SetBounds(x,35,width,34); parent.Controls.Add(b);
            // Dim unavailable actions so it is clear a player must be selected first.
            b.EnabledChanged += (s,e) => b.BackColor = b.Enabled ? mint : Color.FromArgb(58, 84, 96);
            b.Click += async (s,e) => { try { await action(); } catch(Exception ex) { notice.Text = ex.Message; } }; return b;
        }
        Button MakeButton(string text) { return new Button { Text = text, FlatStyle = FlatStyle.Flat, BackColor = mint, ForeColor = Color.FromArgb(10, 31, 39), Font = new Font("Segoe UI", 10f, FontStyle.Bold) }; }
        string Build()
        {
            try { string tag = File.ReadAllText(Path.Combine(root,"current.txt")).Trim(); if(System.Text.RegularExpressions.Regex.IsMatch(tag,"^[a-zA-Z0-9_-]+$")) return Path.Combine(root,tag); } catch(IOException) { } catch(UnauthorizedAccessException) { }
            return "";
        }
        Process World(string build)
        {
            if (build == "") return null;
            try {
                int pid = Int32.Parse(File.ReadAllText(Path.Combine(build,"run/rro-server.pid")).Trim());
                var process = Process.GetProcessById(pid);
                if (!process.HasExited && String.Equals(process.MainModule.FileName, Path.Combine(build,"node.exe"), StringComparison.OrdinalIgnoreCase)) return process;
                process.Dispose();
            } catch { } return null;
        }
        bool Running(string build) { using(var p = World(build)) return p != null; }
        bool Starting { get { return launcher != null && !launcher.HasExited; } }
        int Port()
        {
            foreach (var file in new[] { "public-runtime.json", "config.json" }) try { return Convert.ToInt32(json.Deserialize<Dictionary<string,object>>(File.ReadAllText(Path.Combine(root,"world",file)))["port"]); } catch { }
            return 8788;
        }
        Dictionary<string,object> Call(string build, string path, object body = null)
        {
            string token = File.ReadAllText(Path.Combine(build,"run/rro-control.token")).Trim();
            var serializer = new JavaScriptSerializer(); var request = (HttpWebRequest)WebRequest.Create("http://127.0.0.1:" + Port() + "/v1/local-admin/" + path);
            request.Proxy = null; request.AllowAutoRedirect = false; request.Timeout = 5000; request.ReadWriteTimeout = 5000; request.Headers["x-rro-control-token"] = token;
            if(body != null) { request.Method = "POST"; request.ContentType = "application/json"; var bytes = Encoding.UTF8.GetBytes(serializer.Serialize(body)); request.ContentLength = bytes.Length; using(var stream = request.GetRequestStream()) stream.Write(bytes,0,bytes.Length); }
            try { using(var response = request.GetResponse()) using(var reader = new StreamReader(response.GetResponseStream())) return serializer.Deserialize<Dictionary<string,object>>(reader.ReadToEnd()); }
            catch(WebException ex) { if(ex.Response != null) using(var reader = new StreamReader(ex.Response.GetResponseStream())) { var raw = serializer.Deserialize<Dictionary<string,object>>(reader.ReadToEnd()); if(raw.ContainsKey("error")) throw new InvalidOperationException(Value((Dictionary<string,object>)raw["error"],"message")); } throw; }
        }
        bool checkingLauncher, receivedUpdate;
        string launcherWarning = "";

        // A replacement initializes its UI and checks the bundled resources before
        // the current launcher releases the dashboard. A late or failed candidate
        // never gets permission to start the world.
        const string TransferPrefix = @"Local\RRO.Server.Update.";
        async Task SwitchLauncher(string app)
        {
            string key = Guid.NewGuid().ToString("N");
            using(var ready = new EventWaitHandle(false, EventResetMode.ManualReset, TransferPrefix+key+".ready"))
            using(var activate = new EventWaitHandle(false, EventResetMode.ManualReset, TransferPrefix+key+".activate"))
            using(var next = Process.Start(new ProcessStartInfo(app, "--server-update "+key) {
                UseShellExecute=false, WorkingDirectory=Path.GetDirectoryName(app)
            })) {
                var elapsed = Stopwatch.StartNew();
                while(!ready.WaitOne(0)) {
                    if(next.HasExited || elapsed.Elapsed.TotalSeconds >= 20)
                        throw new InvalidOperationException("The replacement launcher did not start.");
                    await Task.Delay(100);
                }
                if(next.HasExited || IsDisposed || allowedClose) throw new InvalidOperationException("Launcher change interrupted.");
                DisconnectRemote();
                allowedClose = true;
                activate.Set();
                Close();
            }
        }

        // The verified startup script can perform a one-time handoff from the
        // two dashboard builds that predate native updates on restart. Only
        // their original, published Windows executables can be asked to close.
        static bool LegacyPanel(Process panel, Process startup)
        {
            using(var current = Process.GetCurrentProcess())
                if(panel.SessionId!=current.SessionId || startup.SessionId!=panel.SessionId) return false;
            if(panel.MainWindowHandle==IntPtr.Zero || panel.MainWindowTitle!="Rush & Revenue Online — Server" ||
                startup.ProcessName!="powershell" || panel.StartTime > startup.StartTime) return false;
            var oldApp = new FileInfo(panel.MainModule.FileName);
            if(oldApp.Length > 20 * 1024 * 1024) return false;
            string hash = Program.Hash(File.ReadAllBytes(oldApp.FullName));
            return hash=="b11b9448be2e18f1712d09547b412c2196d6336d7160e2e51611e18b930deb7f" || // 35.1
                   hash=="b91762c937b9137c8acf602612158f6507effe7a04dce5fa5ac32f11eccb6580";   // 36.1
        }

        internal bool ReceiveUpdate(string[] args)
        {
            Guid key;
            if((args.Length!=2 && args.Length!=4) || !Guid.TryParseExact(args[1],"N",out key)) return false;
            string name=TransferPrefix+key.ToString("N");
            try {
                using(var ready=EventWaitHandle.OpenExisting(name+".ready"))
                using(var activate=EventWaitHandle.OpenExisting(name+".activate"))
                using(var panel=args.Length==4 ? Process.GetProcessById(Int32.Parse(args[2])) : null)
                using(var startup=args.Length==4 ? Process.GetProcessById(Int32.Parse(args[3])) : null) {
                    if(panel!=null && (!LegacyPanel(panel,startup) || Running(Build()))) return false;
                    if(!RemoteSelfTest() || !Program.Resource("bootstrap.ps1").Contains("Get-VerifiedStartup") ||
                        !Program.Resource("startup.ps1").Contains("Start-Server") || Handle==IntPtr.Zero) return false;
                    ready.Set();
                    if(!activate.WaitOne(30000)) return false;
                    // Wait until the old panel's startup helper has returned and
                    // released launcher.lock. Closing earlier would cancel startup.
                    if(panel!=null) {
                        if(!startup.WaitForExit(20000) || Running(Build())) return false;
                        if(!panel.HasExited && (!panel.CloseMainWindow() || !panel.WaitForExit(15000))) return false;
                    }
                    receivedUpdate=true;
                    return true;
                }
            } catch(Exception) { return false; }
        }

        async Task CheckUpdate()
        {
            busy = checkingLauncher = true;
            launcherWarning = "";
            status.Text = "Checking for launcher updates…";
            UpdateActions();
            try {
                string app = await Task.Run(() => ShellUpdate.FindNewShell());
                if(app!=null) {
                    status.Text = "Updating the server launcher…";
                    await SwitchLauncher(app);
                }
            } catch(Exception ex) {
                launcherWarning = "Launcher update failed. Continuing with the installed launcher.";
                notice.Text = launcherWarning + " " + ex.Message;
            } finally { checkingLauncher = busy = false; }
        }

        async Task StartWorld(bool alreadyChecked = false)
        {
            if(busy || restartPending || Starting || Running(Build()) || allowedClose) return;
            if(!alreadyChecked) await CheckUpdate();
            if(allowedClose || IsDisposed || Starting || Running(Build())) return;
            busy = true; startupLog = ""; status.Text = "Starting and checking for game updates…"; UpdateActions();
            try {
                launcher = new Process { StartInfo = Program.StartupProcess(root), EnableRaisingEvents = true };
                launcher.OutputDataReceived += StartupOutput; launcher.ErrorDataReceived += StartupOutput;
                launcher.Start(); launcher.BeginOutputReadLine(); launcher.BeginErrorReadLine(); notice.Text = launcherWarning != "" ? launcherWarning : "Starting server. First-time Tailscale setup may open your browser.";
            } catch(Exception ex) { notice.Text = ex.Message; if(launcher != null) launcher.Dispose(); launcher = null; }
            finally { busy = false; UpdateActions(); }
            await RefreshPanel();
        }
        void StartupOutput(object sender, DataReceivedEventArgs e)
        {
            if(e.Data == null || IsDisposed || !IsHandleCreated) return;
            try { BeginInvoke((Action)(() => { startupLog += e.Data + Environment.NewLine; if(startupLog.Length > 65536) startupLog = startupLog.Substring(startupLog.Length - 65536); if(!Running(Build())) status.Text = e.Data.Length > 120 ? e.Data.Substring(0,120) : e.Data; })); } catch(InvalidOperationException) { }
        }
        async Task<bool> StopWorld()
        {
            if(busy) return false; busy = true; status.Text = "Saving and stopping…"; UpdateActions();
            try {
                string build = Build();
                using(var world = World(build)) {
                    if(world != null) { await Task.Run(() => Call(build,"shutdown",new Dictionary<string,object>())); if(!await Task.Run(() => world.WaitForExit(30000))) throw new InvalidOperationException("The world has not finished saving. Try again shortly."); }
                    else if(Starting) { launcher.Kill(); await Task.Run(() => launcher.WaitForExit(10000)); }
                }
                if(Running(Build())) throw new InvalidOperationException("Server still running. Try Stop again.");
                if(Starting && !await Task.Run(() => launcher.WaitForExit(10000))) throw new InvalidOperationException("Launcher is still closing. Try again shortly.");
                for(int i=0;i<20;i++) { try { if(Directory.Exists(root)) using(File.Open(Path.Combine(root,"launcher.lock"),FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None)) {} break; } catch(IOException) { if(i==19) throw; } await Task.Delay(250); }
                notice.Text = "Server stopped."; return true;
            } catch(Exception ex) { notice.Text = ex.Message; return false; }
            finally { busy = false; UpdateActions(); }
        }
        async Task ScheduleRestart()
        {
            if(busy || restartPending || !Running(Build()))return;
            int seconds; string reason;
            using(var dialog=new Form{Text="Schedule server restart",ClientSize=new Size(430,215),FormBorderStyle=FormBorderStyle.FixedDialog,StartPosition=FormStartPosition.CenterParent,MinimizeBox=false,MaximizeBox=false}) {
                var label=new Label{Text="Give players time to finish their activities.",Location=new Point(16,14),AutoSize=true};
                var duration=new NumericUpDown{Minimum=30,Maximum=600,Increment=30,Value=60,Location=new Point(16,48),Width=130};
                var units=new Label{Text="seconds before restart",Location=new Point(158,50),AutoSize=true};
                var input=new TextBox{Location=new Point(16,88),Size=new Size(398,60),Multiline=true,MaxLength=160,Text="Server maintenance"};
                var confirm=new Button{Text="Schedule restart",DialogResult=DialogResult.OK,Location=new Point(250,168),Size=new Size(164,32)};
                dialog.Controls.AddRange(new Control[]{label,duration,units,input,confirm}); dialog.AcceptButton=confirm;
                if(dialog.ShowDialog(this)!=DialogResult.OK)return; seconds=(int)duration.Value; reason=input.Text;
            }
            string build=Build();
            Dictionary<string,object> state=null;
            bool oldServer=false;
            busy=true;UpdateActions();
            try { state=await Task.Run(()=>Call(build,"restart",new{seconds=seconds,reason=reason})); }
            catch(InvalidOperationException ex) { if(ex.Message.Contains("Unknown local administration endpoint"))oldServer=true;else throw; }
            finally { busy=false;UpdateActions(); }
            if(oldServer) {
                if(MessageBox.Show("The running server predates restart countdowns. Restart now to install the update?",Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)==DialogResult.Yes)
                    if(await StopWorld())await StartWorld();
                return;
            }
            await TrackRestart(build,state);
        }
        async Task RecoverScheduledRestart()
        {
            string build=Build();
            try {
                var state=await Task.Run(()=>Call(build,"notices"));
                if(state.ContainsKey("restart") && state["restart"]!=null && !restartPending)await TrackRestart(build,state);
            } catch(InvalidOperationException){} catch(IOException){}
        }
        async Task TrackRestart(string build,Dictionary<string,object> state)
        {
            var scheduled=(Dictionary<string,object>)state["restart"];
            restartDeadline=DateTime.UtcNow.AddMilliseconds(Math.Max(0,Convert.ToInt64(scheduled["deadline"])-Convert.ToInt64(state["serverTime"])));
            restartPending=true; int generation=++restartGeneration;
            notice.Text="Restart countdown sent to all players."; UpdateActions();
            await WaitForRestart(build,generation);
        }
        async Task WaitForRestart(string build,int generation)
        {
            using(var world=World(build)) {
                while(restartPending && generation==restartGeneration && world!=null && !world.HasExited) {
                    await Task.Delay(250);
                    if(DateTime.UtcNow>restartDeadline.AddSeconds(45)) { restartPending=false;notice.Text="World has not exited. Check server logs or use Stop.";UpdateActions();return; }
                }
            }
            if(!restartPending || generation!=restartGeneration || allowedClose)return;
            busy=true;status.Text="Saving world and restarting…";UpdateActions();
            try {
                if(Starting && !await Task.Run(()=>launcher.WaitForExit(30000)))throw new InvalidOperationException("Previous launcher is still closing.");
                for(int i=0;i<40;i++) {
                    try { using(File.Open(Path.Combine(root,"launcher.lock"),FileMode.OpenOrCreate,FileAccess.ReadWrite,FileShare.None)){} break; }
                    catch(IOException){if(i==39)throw;}
                    await Task.Delay(250);
                }
                restartPending=false; busy=false;
                notice.Text="Restarting with the latest production build.";
                await StartWorld();
            } catch(Exception ex) { restartPending=false;notice.Text=ex.Message; }
            finally {busy=false;if(!IsDisposed)UpdateActions();}
        }
        async Task CancelRestart()
        {
            if(!restartPending || busy)return;
            busy=true;UpdateActions();
            try {
                await Task.Run(()=>Call(Build(),"cancel-restart",new Dictionary<string,object>()));
                restartPending=false;restartGeneration++;notice.Text="Restart cancelled. Players have been notified.";
            } finally {busy=false;UpdateActions();}
        }
        async Task Announce()
        {
            if(!Running(Build()) || busy)return;
            string message;
            using(var dialog=new Form{Text="Server-wide announcement",ClientSize=new Size(440,190),FormBorderStyle=FormBorderStyle.FixedDialog,StartPosition=FormStartPosition.CenterParent,MinimizeBox=false,MaximizeBox=false}) {
                var label=new Label{Text="Send a message to all connected players.",Location=new Point(16,14),AutoSize=true};
                var input=new TextBox{Location=new Point(16,45),Size=new Size(408,80),Multiline=true,MaxLength=240};
                var confirm=new Button{Text="Send announcement",DialogResult=DialogResult.OK,Location=new Point(245,141),Size=new Size(179,32)};
                confirm.Enabled=false;input.TextChanged+=(s,e)=>confirm.Enabled=input.Text.Trim().Length>0;
                dialog.Controls.AddRange(new Control[]{label,input,confirm});
                if(dialog.ShowDialog(this)!=DialogResult.OK)return;message=input.Text.Trim();
            }
            await Task.Run(()=>Call(Build(),"announce",new{message=message}));notice.Text="Announcement sent.";
        }
        async void ClosingPanel(object sender, FormClosingEventArgs e)
        {
            if(allowedClose) return;
            if(!Starting && !Running(Build()) && !busy) return;
            e.Cancel = true;
            if(restartPending) {
                if(MessageBox.Show("A restart countdown is active. Cancel it and stop the world now?",Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
                try { await CancelRestart(); } catch(Exception ex) { notice.Text=ex.Message;return; }
                if(restartPending)return;
            }
            if(await StopWorld()) { allowedClose = true; Close(); }
        }
        void UpdateActions()
        {
            credits.Enabled = PackageCredits.Installed(root) != null;
            bool running = Running(Build()); start.Enabled = !busy && !restartPending && !running && !Starting; stop.Enabled = !busy && !restartPending && (running || Starting); restart.Enabled = !busy && !restartPending && running;
            cancelRestart.Enabled=!busy && restartPending && running;announce.Enabled=!busy && running;
            bool selected=!busy && running && players.SelectedItems.Count==1;
            var row=selected?(Dictionary<string,object>)players.SelectedItems[0].Tag:null;
            bool online=selected && Flag(row,"online"), banned=selected && Flag(row,"banned");
            grant.Enabled=selected; skills.Enabled=selected && Value(row,"id")!="";
            respawn.Enabled=online && !banned; kick.Enabled=online; ban.Enabled=selected && !banned; unban.Enabled=banned;
            bringCar.Enabled=online && !banned && Value(row,"id")!="" && !Flag(row,"respawnPending");
            bool all=playerScope.SelectedIndex==1;
            playerSearch.Enabled=all; search.Enabled=running; previousPage.Enabled=running && all && accountPage>0; nextPage.Enabled=running && all && hasMore;
            pageLabel.Text=all?"Page "+(accountPage+1):"";
        }
        static string Value(Dictionary<string,object> row,string key) { object value; return row.TryGetValue(key,out value) && value != null ? Convert.ToString(value) : ""; }
        static bool Flag(Dictionary<string,object> row,string key) { return row!=null && Value(row,key)=="True"; }
        static string PlayerKey(Dictionary<string,object> row) { return Value(row,"accountId")+"/"+Value(row,"id"); }
        static string Tail(string path)
        {
            try { using(var s = new FileStream(path,FileMode.Open,FileAccess.Read,FileShare.ReadWrite | FileShare.Delete)) { long offset = Math.Max(0,s.Length-65536); s.Seek(offset,SeekOrigin.Begin); using(var reader = new StreamReader(s)) { if(offset>0) reader.ReadLine(); return reader.ReadToEnd(); } } } catch(IOException) { return ""; } catch(UnauthorizedAccessException) { return ""; }
        }
        void RefreshLog(string build)
        {
            string text = logType.SelectedIndex == 2 || build == "" ? startupLog : Tail(Path.Combine(build,"logs",logType.SelectedIndex == 1 ? "server-hitches.jsonl" : "server.log"));
            if(text == "") text = "No log entries yet.";
            if(text == lastLog) return; int pos = log.SelectionStart; bool atEnd = pos + log.SelectionLength >= log.TextLength;
            log.Text = lastLog = text; log.SelectionStart = atEnd ? log.TextLength : Math.Min(pos,log.TextLength); log.ScrollToCaret();
        }
        void RefreshMetrics(string build, bool running) { performance.RefreshSamples(build,running); metrics.Text=performance.Summary; }
        async Task RefreshPanel()
        {
            if(polling || IsDisposed) return; polling = true;
            try {
                string build = Build(); bool running = Running(build);
                version.ShowBuild(build, running);
                if(restartPending && !busy) {
                    int left=Math.Max(0,(int)Math.Ceiling((restartDeadline-DateTime.UtcNow).TotalSeconds));
                    status.Text=left>0?String.Format("●  Restart in {0}:{1:00}",left/60,left%60):"●  Waiting for world shutdown…";
                } else if(!busy && (running || !Starting)) status.Text = running ? "●  World online" : launcher != null && launcher.ExitCode != 0 ? "●  Startup failed — see Startup output" : "○  World stopped";
                try { address.Text = File.ReadAllText(Path.Combine(root,"world/public-address.txt")).Trim(); } catch { address.Text="Public address appears after setup"; }
                RefreshLog(build); RefreshMetrics(build,running); UpdateActions();
                bool all=playerScope.SelectedIndex==1;
                if(++refreshCount % (all?15:2)==0 || refreshAccounts || !running) {
                    if(!running) players.Items.Clear();
                    else try {
                        refreshAccounts=false;
                        string path=all?"accounts?search="+Uri.EscapeDataString(playerSearch.Text)+"&page="+accountPage:"players";
                        var data=await Task.Run(()=>Call(build,path));
                        if(all!=(playerScope.SelectedIndex==1) || refreshAccounts)return;
                        hasMore=Flag(data,"hasMore"); UpdatePlayers(PlayerRows(data["players"]));
                        if(notice.Text.StartsWith("Player list unavailable:"))notice.Text="";
                    } catch(Exception ex) { notice.Text = "Player list unavailable: " + ex.Message; }
                }
            } finally { polling = false; }
        }
        internal static IEnumerable<Dictionary<string,object>> PlayerRows(object value)
        {
            var array=value as IEnumerable;
            if(array==null || value is string || value is IDictionary)throw new InvalidDataException("Invalid player list response.");
            foreach(var valueRow in array) {
                var row=valueRow as Dictionary<string,object>;
                if(row==null)throw new InvalidDataException("Invalid player row.");
                yield return row;
            }
        }
        void UpdatePlayers(IEnumerable<Dictionary<string,object>> rows)
        {
            string selected = players.SelectedItems.Count == 1 ? PlayerKey((Dictionary<string,object>)players.SelectedItems[0].Tag) : "";
            players.BeginUpdate(); players.Items.Clear();
            foreach(var p in rows) {
                double cents; Double.TryParse(Value(p,"cashCents"),out cents);
                long seen; Int64.TryParse(Value(p,"lastSeen"),out seen);
                var characterName=Value(p,"name");
                var item = new ListViewItem(new[] { characterName==""?"Character setup":characterName,Value(p,"username"),Flag(p,"banned")?"Banned":Value(p,"location") + (Flag(p,"respawnPending") ? " (return queued)" : ""),(cents/100).ToString("C"),Value(p,"skillPoints"),(seen>0?Math.Max(0,(DateTime.UtcNow-new DateTime(1970,1,1,0,0,0,DateTimeKind.Utc).AddMilliseconds(seen)).TotalSeconds).ToString("0")+"s":"—") });
                item.Tag=p; item.ToolTipText=Flag(p,"banned")?Value(p,"banReason"):Value(p,"username"); players.Items.Add(item); if(PlayerKey(p)==selected)item.Selected=true;
            }
            players.EndUpdate(); UpdateActions();
        }
        async Task PlayerAction(string action, Dictionary<string,object> target = null)
        {
            if(busy) return;
            // A context-menu action keeps the row it was opened on, even if the list refreshed meanwhile.
            if(target == null) { if(players.SelectedItems.Count != 1) return; target=(Dictionary<string,object>)players.SelectedItems[0].Tag; }
            var player=target;
            string id=Value(player,"id"), accountId=Value(player,"accountId"), name=Value(player,"name"), username=Value(player,"username"), reason=""; int amount = 0;
            if(action == "respawn") { if(MessageBox.Show("Return " + name + " home and end their current activity?",Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes) return; }
            else if(action=="bring-car") {
                if(MessageBox.Show("Park the selected car near " + name + "? They must be on foot. They stay where they are and pay nothing.",Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
            }
            else if(action=="kick"||action=="unban") {
                string question=action=="kick"?"Sign "+username+" out of every session?":"Allow "+username+" to sign in again?";
                if(MessageBox.Show(question,Text,MessageBoxButtons.YesNo,MessageBoxIcon.Question)!=DialogResult.Yes)return;
            }
            else if(action=="ban") using(var dialog=new Form{Text="Ban account",ClientSize=new Size(420,170),FormBorderStyle=FormBorderStyle.FixedDialog,StartPosition=FormStartPosition.CenterParent,MinimizeBox=false,MaximizeBox=false}) {
                var label=new Label{Text="Ban "+username+" until manually unbanned?",Location=new Point(15,15),Size=new Size(390,25)};
                var input=new TextBox{Location=new Point(15,50),Size=new Size(390,60),Multiline=true,MaxLength=240,Text="Contact the server administrator."};
                var confirm=new Button{Text="Ban",DialogResult=DialogResult.OK,Location=new Point(318,125),Width=87};
                dialog.Controls.AddRange(new Control[]{label,input,confirm});
                if(dialog.ShowDialog(this)!=DialogResult.OK)return; reason=input.Text;
            }
            else using(var dialog = new Form { Text = action=="money"?"Grant money":"Grant skill points", ClientSize = new Size(350,145), FormBorderStyle = FormBorderStyle.FixedDialog, StartPosition = FormStartPosition.CenterParent, MinimizeBox=false,MaximizeBox=false }) {
                var label = new Label { Text = "Amount for " + name, Location = new Point(15,15), AutoSize = true }; var number = new NumericUpDown { Minimum=1,Maximum=action=="money"?1000000:10000,Value=action=="money"?1000:1,Location=new Point(15,45),Width=310 };
                var confirm = new Button { Text="Grant",DialogResult=DialogResult.OK,Location=new Point(240,95),Width=85 }; dialog.Controls.AddRange(new Control[]{label,number,confirm}); dialog.AcceptButton=confirm;
                if(dialog.ShowDialog(this)!=DialogResult.OK)return; amount=(int)number.Value*(action=="money"?100:1);
            }
            busy=true; UpdateActions();
            try { var result = await Task.Run(() => Call(Build(),"player-action",new { id=id,accountId=accountId,action=action,amount=amount,reason=reason })); notice.Text=Value(result,"message"); refreshAccounts=true; }
            finally { busy=false; UpdateActions(); }
            await RefreshPanel();
        }
        void OpenLogs() { string b=Build(); if(b!="")OpenFolder(Path.Combine(b,"logs")); }
        void OpenFolder(string path) { if(Directory.Exists(path))Process.Start("explorer.exe", "\""+path+"\""); else notice.Text="Folder appears after the first server start."; }
    }
}


