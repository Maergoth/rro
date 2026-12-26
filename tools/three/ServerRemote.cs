using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace RushRevenueLauncher
{
    sealed partial class ServerForm
    {
        static readonly string[] RemoteAssets = { "index.html", "app.js", "app.css", "bridge.mjs" };
        string RemotePath { get { return Path.Combine(root, "remote-admin"); } }
        string RemoteProfile { get { return Path.Combine(RemotePath, "owner.json"); } }
        Process remote;
        string remoteUrl = "", remoteOwner = "", remoteError = "";
        bool remoteEnabled, remoteBrowser;
        int remoteAttempts;

        internal static bool RemoteSelfTest()
        {
            foreach (var file in RemoteAssets)
                if (String.IsNullOrWhiteSpace(Program.Resource("remote." + file))) return false;
            var sample = new Dictionary<string,object> { { "message", "Café" } };
            return Value(ReadRemote(WriteRemote(sample)), "message") == "Café" &&
                RedactRemote("ready\nAuthorization: secret").Trim() == "ready\n[private]";
        }

        Task ConfigureRemote()
        {
            bool configured = remoteEnabled || File.Exists(RemoteProfile);
            if (configured) {
                using (var dialog = SettingsWindow("Remote access", 253))
                using (var pulse = new System.Windows.Forms.Timer { Interval=400 }) {
                    var heading = RemoteLabel(dialog,"",16,26,true);
                    var info = RemoteLabel(dialog,"",49,56,false);
                    var link = RemoteText(dialog,109,492,false);
                    link.ReadOnly = true;
                    var copy = RemoteButton(dialog,"",18,154,110);
                    Action refresh = () => {
                        bool ready = remoteUrl != "";
                        heading.Text = ready ? (remoteBrowser ? "Browser sign-in" : "Private Tailscale access") : "Remote access";
                        info.Text = ready ? (remoteBrowser ?
                            "Open the link in any browser and sign in as " + remoteOwner + ". Keep the laptop awake and the server panel open." :
                            "Open the link on a device signed in to Tailscale as " + remoteOwner + ".") :
                            (remoteError != "" ? remoteError : "Connecting to Tailscale…");
                        if (link.Text != remoteUrl || copy.Text == "") {
                            link.Text = remoteUrl;
                            copy.Text = ready ? "Copy link" : "Retry";
                        }
                        copy.Enabled = ready || remote == null;
                    };
                    pulse.Tick += (s,e) => refresh();
                    refresh();
                    pulse.Start();
                    copy.Click += (s,e) => {
                        if (remoteUrl != "") {
                            try { Clipboard.SetText(remoteUrl); copy.Text = "Copied"; }
                            catch { link.Focus(); link.SelectAll(); copy.Text="Use Ctrl+C"; }
                        } else if (remote == null) {
                            if (!File.Exists(RemoteProfile)) { dialog.DialogResult = DialogResult.Yes; return; }
                            remoteAttempts=0;
                            ResumeRemote();
                            refresh();
                        }
                    };
                    var change = RemoteButton(dialog,"Change access",136,154,140);
                    change.DialogResult = DialogResult.Yes;
                    var disable = RemoteButton(dialog,"Disable",284,154,105);
                    disable.DialogResult = DialogResult.No;
                    var done = RemoteButton(dialog,"Close",397,154,113);
                    done.DialogResult = DialogResult.Cancel;
                    dialog.CancelButton = done;
                    RemoteLabel(dialog,"Changing access or disabling Remote signs out all browsers.",203,40,false);
                    var choice=dialog.ShowDialog(this);
                    if (choice == DialogResult.No) DisableRemote();
                    if (choice != DialogResult.Yes) return Task.FromResult(0);
                }
            }

            using (var dialog = SettingsWindow("Set up remote access", 475)) {
                RemoteLabel(dialog,"Access the server dashboard",17,29,true);
                var signIn = new RadioButton { Text="Browser sign-in", AutoSize=true, Location=new Point(18,55) };
                var personal = new RadioButton { Text="Private Tailscale access", AutoSize=true, Location=new Point(228,55) };
                dialog.Controls.AddRange(new Control[] { signIn,personal });
                var help = RemoteLabel(dialog,"",97,68,false);
                var userLabel = RemoteLabel(dialog,"Admin username",170,24,false);
                var username=RemoteText(dialog,195,492,false);
                username.MaxLength=64; username.Text="admin";
                var passLabel = RemoteLabel(dialog,"Admin password   ·   16 to 128 characters",236,25,false);
                var password=RemoteText(dialog,261,365,true);
                var generate=RemoteButton(dialog,"Generate",391,257,119);
                var confirmLabel = RemoteLabel(dialog,"Confirm password",297,25,false);
                var confirm=RemoteText(dialog,322,365,true);
                var show = new CheckBox { Text="Show",AutoSize=true };
                show.Location = new Point(399,324);
                dialog.Controls.Add(show);
                show.CheckedChanged += (s,e) => { password.UseSystemPasswordChar=confirm.UseSystemPasswordChar=!show.Checked; };
                generate.Click += (s,e) => {
                    byte[] bytes=new byte[24];
                    using(var rng=System.Security.Cryptography.RandomNumberGenerator.Create()) rng.GetBytes(bytes);
                    password.Text=confirm.Text=Convert.ToBase64String(bytes).Replace('/','_').Replace('+','-');
                    show.Checked=true;
                    password.Focus(); password.SelectAll();
                };
                var feedback = RemoteLabel(dialog,"",362,49,false);
                var enable = RemoteButton(dialog,"",18,423,294);
                var cancel = RemoteButton(dialog,"Cancel",381,423,129);
                cancel.DialogResult = DialogResult.Cancel;
                dialog.CancelButton=cancel; dialog.AcceptButton=enable;
                signIn.CheckedChanged += (s,e) => {
                    bool browser=signIn.Checked;
                    userLabel.Visible=passLabel.Visible=confirmLabel.Visible=browser;
                    username.Visible=password.Visible=confirm.Visible=generate.Visible=show.Visible=browser;
                    feedback.Top=browser?362:166;
                    enable.Top=cancel.Top=browser?423:214;
                    dialog.ClientSize=new Size(528,browser?475:266);
                    help.Text=browser ?
                        "Publish an HTTPS sign-in page on port 10000. Anyone with this login can control the server and all player accounts. Only the laptop needs Tailscale." :
                        "Only devices using the laptop owner’s Tailscale login can connect. The dashboard stays on private HTTPS port 8443.";
                    feedback.Text=browser ? "Save this separate login in your password manager. You can reset it here by changing access." :
                        "The dashboard runs while the server panel stays open.";
                    enable.Text=browser ? "Enable browser sign-in" : "Enable private access";
                    if (!browser) show.Checked=false;
                };
                signIn.Checked=true;
                enable.Click += (s,e) => {
                    if (signIn.Checked) {
                        if (username.Text.Trim().Length==0) { feedback.Text="Enter an admin username."; username.Focus(); return; }
                        if (password.Text.Trim().Length<16) { feedback.Text="Use at least 16 characters or choose Generate."; password.Focus(); return; }
                        if (password.Text!=confirm.Text) { feedback.Text="The two passwords do not match."; confirm.Focus(); return; }
                    }
                    dialog.DialogResult=DialogResult.OK;
                };
                if (dialog.ShowDialog(this)==DialogResult.OK) {
                    if (configured) DisableRemote();
                    remoteAttempts=0;
                    if (signIn.Checked) EnableRemote(true,username.Text.Trim(),password.Text);
                    else EnableRemote(true);
                }
                password.Clear(); confirm.Clear();
            }
            return Task.FromResult(0);
        }

        Form SettingsWindow(string title,int height)
        {
            return new Form { Text=title, StartPosition=FormStartPosition.CenterParent,
                BackColor=BackColor, ForeColor=ForeColor, Font=Font, ClientSize=new Size(528,height),
                FormBorderStyle=FormBorderStyle.FixedDialog, MinimizeBox=false, MaximizeBox=false };
        }
        Label RemoteLabel(Form dialog,string text,int y,int height,bool title)
        {
            var label=new Label { Text=text, UseMnemonic=false, AutoEllipsis=true };
            if (title) { label.Font=new Font("Segoe UI",13,FontStyle.Bold); label.ForeColor=mint; }
            label.SetBounds(18,y,492,height); dialog.Controls.Add(label); return label;
        }
        TextBox RemoteText(Form dialog,int y,int width,bool secret)
        {
            var input=new TextBox { UseSystemPasswordChar=secret, MaxLength=secret?128:1024, BackColor=panel, ForeColor=Color.WhiteSmoke };
            input.SetBounds(18,y,width,32); dialog.Controls.Add(input); return input;
        }
        Button RemoteButton(Form dialog,string text,int x,int y,int width)
        {
            var button=MakeButton(text);
            button.SetBounds(x,y,width,35); dialog.Controls.Add(button); return button;
        }

        void DisableRemote()
        {
            DisconnectRemote();
            File.Delete(RemoteProfile);
            notice.Text = "Remote access disabled.";
        }

        void DisconnectRemote()
        {
            remoteEnabled = false;
            var child = remote;
            remote = null; remoteUrl = remoteOwner = "";
            if (child == null) return;
            // Closing stdin removes the foreground Serve session, also on launcher exit.
            try { child.StandardInput.Close(); child.WaitForExit(1500); } catch (IOException) {} catch (InvalidOperationException) {}
        }

        void ResumeRemote()
        {
            if (File.Exists(RemoteProfile)) EnableRemote(false);
        }

        // The previous process may still be releasing its node.exe or its
        // foreground Tailscale route. A disabled profile must never be revived.
        async void RetryRemote()
        {
            if(!remoteEnabled || ++remoteAttempts > 5) return;
            int attempt = remoteAttempts;
            await Task.Delay(attempt==1 ? 2500 : 30000);
            if(remoteEnabled && !IsDisposed && !allowedClose && remote == null && remoteAttempts==attempt) ResumeRemote();
        }

        void EnableRemote(bool first,string username=null,string password=null)
        {
            if (remote != null || allowedClose || IsDisposed) return;
            remoteEnabled = true; remoteError = "";
            notice.Text = "Connecting the dashboard…";
            try {
                string build = Build();
                if (build == "" || !File.Exists(Path.Combine(build, "node.exe")))
                    throw new InvalidOperationException("Finish the first server installation, then select Remote.");
                Directory.CreateDirectory(RemotePath);
                foreach (string name in RemoteAssets)
                    File.WriteAllText(Path.Combine(RemotePath,name),Program.Resource("remote."+name),new UTF8Encoding(false));
                // A separate copy leaves the running build free for retirement during a patch.
                string runtime = Path.Combine(RemotePath,"node.exe");
                File.Copy(Path.Combine(build,"node.exe"),runtime,true);
                var child = new Process { StartInfo = new ProcessStartInfo(runtime,"bridge.mjs " + (!first ? "--resume" : username!=null ? "--browser" : "--enable")) {
                    UseShellExecute=false, CreateNoWindow=true, WorkingDirectory=RemotePath,
                    RedirectStandardOutput=true, RedirectStandardInput=true, RedirectStandardError=true
                } };
                child.OutputDataReceived += (s,e) => {
                    if (IsDisposed || !IsHandleCreated) return;
                    try { BeginInvoke((Action)(() => RemoteEvent(child,e.Data))); } catch (InvalidOperationException) {}
                };
                child.Start(); remote = child;
                child.BeginOutputReadLine(); child.BeginErrorReadLine();
                // Only the inherited pipe carries the first setup request. Never put a password in process arguments.
                if (first && username!=null)
                    child.StandardInput.WriteLine(WriteRemote(new {setup=new {username,password}}));
            } catch (Exception ex) {
                DisconnectRemote();
                notice.Text = remoteError = "Dashboard unavailable. " + ex.Message;
                if(!first && File.Exists(RemoteProfile)) { remoteEnabled=true; RetryRemote(); }
            }
        }

        // Newline-delimited ASCII on inherited pipes avoids Windows console code page conversion.
        static string WriteRemote(object data)
        {
            return Convert.ToBase64String(Encoding.UTF8.GetBytes(new JavaScriptSerializer().Serialize(data)));
        }
        static Dictionary<string,object> ReadRemote(string line)
        {
            return new JavaScriptSerializer().Deserialize<Dictionary<string,object>>(
                Encoding.UTF8.GetString(Convert.FromBase64String(line)));
        }
        static string RedactRemote(string text)
        {
            return Regex.Replace(text, @"(?im)^.*(?:token|secret|password|authorization|login\.tailscale\.com/|cookie|private.key).*$", "[private]");
        }

        async void RemoteEvent(Process child, string line)
        {
            if (line == null) {
                child.Dispose();
                if (remote != child) return;
                remote = null; remoteUrl = remoteOwner = "";
                if (remoteError == "") remoteError = "Remote access disconnected.";
                notice.Text = remoteError;
                if (!File.Exists(RemoteProfile)) remoteEnabled = false;
                RetryRemote();
                return;
            }
            if (remote != child || !remoteEnabled || IsDisposed) return;
            try {
                var packet = ReadRemote(line);
                if (packet.ContainsKey("ready")) {
                    var uri = new Uri(Value(packet,"ready"));
                    var profile = (Dictionary<string,object>)packet["profile"];
                    remoteBrowser = Value(profile,"mode")=="browser";
                    if (uri.Scheme!="https" || uri.Authority!=Value(profile,"host") || uri.Port!=(remoteBrowser?10000:8443))
                        throw new InvalidOperationException("Dashboard address mismatch.");
                    // Persist only after a verified route is ready and the operator has not disabled it.
                    if (!File.Exists(RemoteProfile)) {
                        try {
                            using (var stream = new FileStream(RemoteProfile,FileMode.CreateNew,FileAccess.Write,FileShare.None))
                            using (var writer = new StreamWriter(stream,new UTF8Encoding(false)))
                                writer.Write(json.Serialize(profile));
                        } catch { DisconnectRemote(); throw; }
                    }
                    remoteUrl = uri.AbsoluteUri; remoteOwner = Value(profile,remoteBrowser?"username":"owner"); remoteAttempts = 0;
                    notice.Text = "Dashboard ready. Click Remote to copy the link.";
                    return;
                }
                if (packet.ContainsKey("error")) { notice.Text = remoteError = Value(packet,"error"); return; }
                var id = Convert.ToInt32(packet["id"]);
                string reply;
                try {
                    object data = await RemoteCommand((Dictionary<string,object>)packet["body"]);
                    reply = WriteRemote(new {id,data});
                } catch (Exception ex) {
                    reply = WriteRemote(new {id,error=RedactRemote(ex.Message)});
                }
                if (remote == child && !child.HasExited) child.StandardInput.WriteLine(reply);
            } catch (Exception ex) { if (!IsDisposed) notice.Text = "Dashboard communication failed. " + ex.Message; }
        }

        // A launcher replacement disconnects the browser. Acknowledge Start
        // before that can happen and report progress in subsequent status reads.
        async void FollowStart()
        {
            try { await StartWorld(); }
            catch (Exception ex) { if (!IsDisposed) notice.Text = ex.Message; }
        }

        async void FollowRestart(string build, Dictionary<string,object> state)
        {
            try { await TrackRestart(build,state); }
            catch (Exception ex) { if (!IsDisposed) notice.Text = ex.Message; }
        }

        async Task<object> RemoteCommand(Dictionary<string,object> cmd)
        {
            string action = Value(cmd,"action"), build = Build();
            bool running = Running(build);
            if (action == "status") return new {
                launcherVersion=Program.ReleaseVersion, checkingLauncher, launcherWarning,
                running, busy, starting=Starting && !running, version=build == "" ? "" : VersionLabel.ReadVersion(build) ?? Path.GetFileName(build),
                address=address.Text, metrics=metrics.Text, samples=performance.RemoteSamples(), notice=RedactRemote(notice.Text),
                restartPending, restartSeconds=restartPending ? Math.Max(0,(int)Math.Ceiling((restartDeadline-DateTime.UtcNow).TotalSeconds)) : 0
            };
            if (action == "logs") {
                string kind = Value(cmd,"kind");
                string text = kind == "startup" || build == "" ? startupLog :
                    Tail(Path.Combine(build,"logs",kind == "hitches" ? "server-hitches.jsonl" : "server.log"));
                return new {text=RedactRemote(text)};
            }
            if (busy || allowedClose) throw new InvalidOperationException("The launcher is busy. Check status and try again.");
            if (action == "start") {
                if (restartPending || running || Starting) throw new InvalidOperationException("The server is already active.");
                FollowStart();
                return new {message="Checking the launcher and game for updates."};
            }
            if (action == "stop") {
                if (restartPending) throw new InvalidOperationException("Cancel the scheduled restart before stopping.");
                if (!running && !Starting) throw new InvalidOperationException("The world is already stopped.");
                if (!await StopWorld()) throw new InvalidOperationException(notice.Text);
                return new {message=notice.Text};
            }
            if (!running) throw new InvalidOperationException("Wait for the world to be online.");
            if (action == "players" || action == "accounts") {
                string path = action == "players" ? action : "accounts?search=" + Uri.EscapeDataString(Value(cmd,"search")) + "&page=" + Convert.ToInt32(cmd["page"]);
                return await Task.Run(()=>Call(build,path));
            }
            if (action == "cancel-restart") {
                if (!restartPending) throw new InvalidOperationException("No restart is scheduled.");
                await CancelRestart();
                return new {message=notice.Text};
            }
            busy=true; UpdateActions();
            try {
                string reason = Value(cmd,"reason");
                switch (action) {
                    case "restart":
                        if (restartPending) throw new InvalidOperationException("A restart is already scheduled.");
                        var state = await Task.Run(()=>Call(build,"restart",new {seconds=Convert.ToInt32(cmd["seconds"]),reason}));
                        FollowRestart(build,state);
                        return new {message="Restart scheduled. The launcher and game will both check for updates."};
                    case "announce":
                        await Task.Run(()=>Call(build,"announce",new {message=Value(cmd,"message")}));
                        notice.Text="Announcement sent.";
                        break;
                    case "player-action":
                        var result = await Task.Run(()=>Call(build,"player-action",new {
                            action=Value(cmd,"operation"), id=Value(cmd,"id"), accountId=Value(cmd,"accountId"),
                            amount=Convert.ToInt32(cmd["amount"]), reason
                        }));
                        notice.Text=Value(result,"message"); refreshAccounts=true;
                        break;
                    default: throw new InvalidOperationException("Unknown dashboard action.");
                }
                return new {message=notice.Text};
            } finally { busy=false; UpdateActions(); }
        }
    }
}
