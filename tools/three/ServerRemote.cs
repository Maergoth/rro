using System;
using System.Collections.Generic;
using System.Diagnostics;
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
        bool remoteEnabled;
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
            const string title = "Private server dashboard";
            if (remoteUrl != "") {
                var result = MessageBox.Show(this,
                    "Only devices signed in to Tailscale as " + remoteOwner + " can use this link.\n\n" +
                    remoteUrl + "\n\nYes — Copy link\nNo — Disable remote access\nCancel — Keep current settings",
                    title, MessageBoxButtons.YesNoCancel, MessageBoxIcon.Information);
                if (result == DialogResult.Yes) { Clipboard.SetText(remoteUrl); notice.Text = "Private dashboard link copied."; }
                else if (result == DialogResult.No) DisableRemote();
            } else if (remoteEnabled || File.Exists(RemoteProfile)) {
                var result = MessageBox.Show(this, (remoteError != "" ? remoteError : "Connecting to Tailscale…") +
                    "\n\nYes — Retry now\nNo — Disable remote access\nCancel — Keep current settings",
                    title, MessageBoxButtons.YesNoCancel, MessageBoxIcon.Information, MessageBoxDefaultButton.Button3);
                if (result == DialogResult.No) DisableRemote();
                if (result == DialogResult.Yes && remote == null) { remoteAttempts = 0; EnableRemote(!File.Exists(RemoteProfile)); }
            } else if (MessageBox.Show(this, "Allow devices signed in to this laptop’s Tailscale account to control the world and player accounts?\n\n" +
                "This creates a private HTTPS page on port 8443 while this panel is open. Click Remote again to copy its link or turn it off.",
                title, MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes) {
                remoteAttempts = 0;
                EnableRemote(true);
            }
            return Task.FromResult(0);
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
            try { child.StandardInput.Close(); } catch (IOException) {} catch (InvalidOperationException) {}
        }

        void ResumeRemote()
        {
            if (File.Exists(RemoteProfile)) EnableRemote(false);
        }

        void EnableRemote(bool first)
        {
            if (remote != null || allowedClose || IsDisposed) return;
            remoteEnabled = true; remoteError = "";
            notice.Text = "Opening private dashboard…";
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
                var child = new Process { StartInfo = new ProcessStartInfo(runtime,"bridge.mjs " + (first ? "--enable" : "--resume")) {
                    UseShellExecute=false, CreateNoWindow=true, WorkingDirectory=RemotePath,
                    RedirectStandardOutput=true, RedirectStandardInput=true, RedirectStandardError=true
                } };
                child.OutputDataReceived += (s,e) => {
                    if (IsDisposed || !IsHandleCreated) return;
                    try { BeginInvoke((Action)(() => RemoteEvent(child,e.Data))); } catch (InvalidOperationException) {}
                };
                child.Start(); remote = child;
                child.BeginOutputReadLine(); child.BeginErrorReadLine();
            } catch (Exception ex) {
                DisconnectRemote();
                notice.Text = remoteError = "Dashboard unavailable. " + ex.Message;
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
                if (remoteEnabled && ++remoteAttempts <= 5) {
                    await Task.Delay(30000);
                    if (remoteEnabled && !IsDisposed && remote == null) ResumeRemote();
                }
                return;
            }
            if (remote != child || !remoteEnabled || IsDisposed) return;
            try {
                var packet = ReadRemote(line);
                if (packet.ContainsKey("ready")) {
                    var uri = new Uri(Value(packet,"ready"));
                    string owner = Value(packet,"owner");
                    // Persist only after a verified route is ready and the operator has not disabled it.
                    if (!File.Exists(RemoteProfile)) {
                        try {
                            using (var stream = new FileStream(RemoteProfile,FileMode.CreateNew,FileAccess.Write,FileShare.None))
                            using (var writer = new StreamWriter(stream,new UTF8Encoding(false)))
                                writer.Write(json.Serialize(new {host=uri.Authority,owner}));
                        } catch { DisconnectRemote(); throw; }
                    }
                    remoteUrl = uri.AbsoluteUri; remoteOwner = owner; remoteAttempts = 0;
                    notice.Text = "Private dashboard ready. Click Remote to copy the link.";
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
                await StartWorld();
                if (!Starting && !Running(Build())) throw new InvalidOperationException(notice.Text);
                return new {message="Checking for updates and starting the world."};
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
                        return new {message="Restart scheduled. The newest production package will be checked at startup."};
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
