import assert from "node:assert/strict";
import {spawnSync} from "node:child_process";
import {existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from "node:fs";
import {tmpdir} from "node:os";
import {join, resolve} from "node:path";
import {test} from "node:test";

test("Windows client launch, settings, full scan and retry", {skip: process.platform !== "win32"}, t => {
  const root = mkdtempSync(join(tmpdir(), "rro launcher "));
  t.after(() => rmSync(root, {recursive: true, force: true, maxRetries: 3}));
  const compiler = join(process.env.WINDIR, "Microsoft.NET", "Framework64", "v4.0.30319", "csc.exe");
  const launcher = readFileSync("tools/three/ClientLauncher.cs", "utf8");
  // Compile the real controls with a local shell check, disposable special folders
  // and a child that records its mode. Never show a window or start a game.
  const imports = launcher.slice(0, launcher.indexOf("namespace RushRevenueLauncher"));
  const controls = launcher.slice(launcher.indexOf("    sealed class VersionLabel"));
  const fixture = join(root, "Fixture.cs"), exe = join(root, "Fixture.exe");
  writeFileSync(fixture, imports + "namespace RushRevenueLauncher {\n" + harness + controls);
  const env = {...process.env, APPDATA: root, LOCALAPPDATA: root,
    TEST_UPDATER: resolve("tools/three/share-update.ps1")};
  delete env.RRO_FULL_SCAN;
  delete env.RRO_WAIT_FOR_PLAY;
  const options = {cwd: root, env, windowsHide: true, timeout: 20000, encoding: "utf8"};
  const compile = spawnSync(compiler, ["/nologo", "/langversion:5", "/platform:x64", "/target:winexe",
    "/reference:System.Windows.Forms.dll", "/reference:System.Drawing.dll", "/reference:System.Web.Extensions.dll",
    "/reference:Microsoft.CSharp.dll", "/out:" + exe, fixture, resolve("tools/three/PackageCredits.cs")], options);
  assert.equal(compile.status, 0, compile.error?.message || compile.stdout + compile.stderr);
  const run = spawnSync(exe, ["--harness"], {...options, timeout: 60000});
  const error = join(root, "failure.txt");
  assert.equal(run.status, 0, existsSync(error) ? readFileSync(error, "utf8") : run.error?.message);
});

test("Windows updater waits after install and graphics prep, once per launch", {skip: process.platform !== "win32"}, t => {
  const root = mkdtempSync(join(tmpdir(), "rro ready "));
  t.after(() => rmSync(root, {recursive: true, force: true, maxRetries: 3}));
  // Use the native shell's actual PowerShell mode and redirected pipes.
  const command = String.raw`
    $ErrorActionPreference='Stop'
    $env:PSModulePath=Join-Path $PSHOME 'Modules'
    . $env:TEST_UPDATER
    function Get-LatestAsset { return @{ id='8'; digest=('sha256:'+'a'*64) } }
    function Install-Package($asset,$digest,$path) {
      [void][IO.Directory]::CreateDirectory("$path\game")
      foreach ($file in 'godot.exe','game\project.godot','installed.ok') {
        [IO.File]::WriteAllText("$path\$file",'test')
      }
      Write-Host 'Installed fixture'
    }
    function Get-ClientRenderer {
      if (!(Test-Install (Get-CachedInstall))) { throw 'Installation incomplete' }
      Write-Host 'Prepared renderer'
      return 'Vulkan'
    }
    function New-ClientStartInfo($exe,$game,$method,$driver,$log) {
      if ($method -ne 'forward_plus' -or $driver -ne 'vulkan') { throw 'Expected Vulkan' }
      $info=[Diagnostics.ProcessStartInfo]::new($env:ComSpec,'/d /c exit 0')
      $info.UseShellExecute=$false
      $info.CreateNoWindow=$true
      return $info
    }
    $build=Install-Latest
    exit (Start-Client $build)
  `;
  function run(input, wait = "1") {
    const result = spawnSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-OutputFormat", "Text",
      "-EncodedCommand", Buffer.from(command, "utf16le").toString("base64")], {
      input, cwd:root, windowsHide:true, timeout:15000, encoding:"utf8",
      env:{...process.env, APPDATA:root, LOCALAPPDATA:root, TEST_UPDATER:resolve("tools/three/share-update.ps1"),
        RRO_CLIENT_ROOT:root, RRO_KIND:"Client", RRO_INITIAL_TAG:"initial", RRO_INITIAL_DIGEST:"", RRO_FULL_SCAN:"",
        RRO_GUI_LAUNCHER:"1", RRO_RUN_LOCAL:"1", RRO_UPDATE_LIBRARY:"1", RRO_WAIT_FOR_PLAY:wait}
    });
    assert.ifError(result.error);
    assert.equal(result.status, 0, result.stdout + result.stderr);
    return result.stdout;
  }
  const canceled = run("CANCEL\r\n");
  assert.match(canceled, /Installed fixture[\s\S]*Prepared renderer[\s\S]*RRO_CLIENT_READY/);
  assert.doesNotMatch(canceled, /Launching/);
  assert.doesNotMatch(run(""), /Launching/);
  const play = run("PLAY\r\n");
  assert.equal(play.match(/RRO_CLIENT_READY/g)?.length, 1);
  assert.equal(play.match(/Checking GitHub/g)?.length, 1);
  assert.match(play, /RRO_CLIENT_READY[\s\S]*Launching graphics renderer: Vulkan/);
  assert.equal(play.match(/Launching graphics renderer:/g)?.length,1);
  const manual = run("", "");
  assert.doesNotMatch(manual, /RRO_CLIENT_READY/);
  assert.match(manual, /Launching graphics renderer: Vulkan/);
});

test("Windows requires Vulkan, ignores old renderer choices and reports graphics startup errors", {skip: process.platform !== "win32"}, t => {
  const root = mkdtempSync(join(tmpdir(), "rro driver "));
  t.after(() => rmSync(root, {recursive:true,force:true,maxRetries:3}));
  const command = String.raw`
    $ErrorActionPreference='Stop'
    $env:PSModulePath=Join-Path $PSHOME 'Modules'
    . $env:TEST_UPDATER
    $cfg=Join-Path $env:APPDATA 'Godot\app_userdata\Rush & Revenue Online\display.cfg'
    [void][IO.Directory]::CreateDirectory((Split-Path $cfg -Parent))
    [void][IO.Directory]::CreateDirectory("$root\rtx-engine")
    [IO.File]::WriteAllText($cfg,'[display]' + [Environment]::NewLine + 'renderer="' + $env:CHOICE + '"')
    function Test-RTXRuntime { return $env:HAS_RTX -eq '1' }
    function Get-CimInstance($class) { return [PSCustomObject]@{Name=$env:GPU} }
    function Initialize-RTXProject($build) { return "$build\rtx-game" }
    function Confirm-Install { $script:booted=$true }
    $original=(Get-Command New-ClientStartInfo).ScriptBlock
    function New-ClientStartInfo($exe,$game,$method,$driver,$log) {
      $info=& $original $exe $game $method $driver $log
      $project=Split-Path $game -Leaf
      if ($project -eq 'game' -and $info.FileName -ne "$root\godot.exe") { throw 'Expected stock engine' }
      if ($project -eq 'rtx-game' -and $info.FileName -ne "$root\rtx-engine\godot.windows.editor.x86_64.exe") { throw 'Expected NVIDIA engine' }
      if ($info.Arguments -ne ('--path "' + $game + '" --rendering-method forward_plus --rendering-driver vulkan --log-file "' + $log + '"')) { throw 'Unexpected arguments' }
      if ($env:RRO_RENDERERS) { throw 'Renderer picker still enabled' }
      Write-Host "Fixture started $project"
      if ($env:MARKER) { [IO.File]::WriteAllText($log,$env:MARKER) }
      $info.FileName=$env:ComSpec
      $info.Arguments='/d /c "echo %DIAGNOSTIC% 1>&2 & exit ' + $env:EXIT_CODE + '"'
      return $info
    }
    exit (Start-Client $root)
  `;
  function launch(gpu,installed,choice,project,{marker="",diagnostic="VK_ERROR_INCOMPATIBLE_DRIVER",exit=9,driver=false}={}){
    const result=spawnSync("powershell.exe",["-NoProfile","-NonInteractive","-OutputFormat","Text",
      "-EncodedCommand",Buffer.from(command,"utf16le").toString("base64")],{
      cwd:root,windowsHide:true,timeout:10000,encoding:"utf8",
      env:{...process.env,APPDATA:root,LOCALAPPDATA:root,TEST_UPDATER:resolve("tools/three/share-update.ps1"),
        RRO_CLIENT_ROOT:root,RRO_KIND:"Client",RRO_INITIAL_TAG:"initial",RRO_INITIAL_DIGEST:"",
        RRO_GUI_LAUNCHER:"1",RRO_RUN_LOCAL:"1",RRO_UPDATE_LIBRARY:"1",RRO_WAIT_FOR_PLAY:"",
        GPU:gpu,HAS_RTX:String(installed),CHOICE:choice,MARKER:marker,EXIT_CODE:String(exit),DIAGNOSTIC:diagnostic,RRO_RENDERERS:"OpenGL,Vulkan,RTX"}
    });
    assert.ifError(result.error);
    assert.equal(result.status,exit,result.stdout+result.stderr);
    assert.deepEqual(result.stdout.match(/Fixture started .+/g),["Fixture started "+project]);
    // ClientLauncher.ErrorMessage uses the first error line and ignores Write-Host metadata.
    const first=result.stderr.split(/\r?\n/).map(line=>{
      if(line.startsWith("<Objs "))return line.match(/<S S="Error">([^<]+)<\/S>/)?.[1];
      return line.trim()==="#< CLIXML"?"":line.trim();
    }).find(Boolean);
    assert.equal(first,driver?"Vulkan required. Update your graphics driver.":"See client-launch.log for details.");
    assert.match(readFileSync(join(root,"Godot","app_userdata","Rush & Revenue Online","display.cfg"),"utf8"),new RegExp('renderer="'+choice+'"'));
  }
  launch("NVIDIA",1,"OpenGL","rtx-game",{driver:true});
  launch("AMD",1,"RTX","game",{driver:true,marker:"Failed to initialize Vulkan",diagnostic:"engine diagnostic"});
  launch("NVIDIA",1,"Vulkan","rtx-game",{driver:true,diagnostic:"Your GPU (test) does not support RenderingDevice, as it does not support Vulkan, Direct3D 12, or Metal."});
  launch("AMD",0,"Vulkan","game",{diagnostic:"vkEnumerateInstanceVersion not available, assuming Vulkan 1.0."});
  launch("NVIDIA",1,"Vulkan","rtx-game",{marker:"- Vulkan multiview not supported",diagnostic:"Unknown initialization failure"});
  launch("NVIDIA",0,"RTX","game",{marker:"Title menu ready"});
  launch("NVIDIA",1,"Vulkan","rtx-game",{marker:"Client v42.1 started"});
  launch("NVIDIA",1,"Vulkan","rtx-game",{exit:75});
  launch("AMD",0,"Vulkan","game",{marker:"Vulkan 1.4.357 - Forward+ - Using Device #0: AMD"});
  launch("NVIDIA",1,"RTX","rtx-game",{marker:"Vulkan 1.4.357 - Forward+ - Streamline - Using Device #0: NVIDIA"});
  launch("AMD",0,"Vulkan","game",{marker:"Could not load project.pck"});
  launch("AMD",0,"Vulkan","game",{diagnostic:"Unknown initialization failure"});
});

const harness = String.raw`
    static class Environment
    {
        public enum SpecialFolder { Programs, DesktopDirectory }
        public static string NewLine = System.Environment.NewLine;
        public static string GetFolderPath(SpecialFolder folder) {
            return Directory.CreateDirectory(folder.ToString()).FullName;
        }
    }

    static class ShellUpdate
    {
        public static string Update;
        public static System.Threading.ManualResetEventSlim Resume = new System.Threading.ManualResetEventSlim(true);
        public static string FindNewShell() { Resume.Wait(5000); return Update; }
    }

    static class Program
    {
        public const string ReleaseVersion = "0.2.0+build.1.1", Kind = "Client";
        public static readonly string AppDirectory = Directory.CreateDirectory("settings").FullName;
        public static readonly string DefaultGameDirectory = Path.GetFullPath("Game path");
        public static string Resource(string file) { return "{\"tag\":\"playtest-1-1\"}"; }
        public static string Hash(byte[] bytes) { return Convert.ToBase64String(bytes); }
        static string driverCase;
        public static ProcessStartInfo StartupProcess(string destination) {
            Check(destination == DefaultGameDirectory, "Updater received the wrong installation folder.");
            if (driverCase != null) {
                // The real PowerShell-to-WinForms path, with updates and network disabled.
                string command = "$env:PSModulePath=Join-Path $PSHOME 'Modules'; . $env:TEST_UPDATER; exit (Start-Client (Get-CachedInstall))";
                var info = new ProcessStartInfo("powershell.exe", "-NoProfile -NonInteractive -OutputFormat Text -EncodedCommand " +
                    Convert.ToBase64String(Encoding.Unicode.GetBytes(command))) {
                    UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true
                };
                info.EnvironmentVariables["RRO_KIND"] = "Client";
                info.EnvironmentVariables["RRO_CLIENT_ROOT"] = destination;
                info.EnvironmentVariables["RRO_UPDATE_LIBRARY"] = "1";
                info.EnvironmentVariables["RRO_RUN_LOCAL"] = "1";
                info.EnvironmentVariables["RRO_GUI_LAUNCHER"] = "1";
                info.EnvironmentVariables["TEST_DRIVER"] = driverCase;
                return info;
            }
            return new ProcessStartInfo(Application.ExecutablePath, "--updater") {
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true
            };
        }

        static void Check(bool test, string message) {
            if (!test) throw new Exception(message);
        }
        static void Wait(Func<bool> done, string message) {
            var timer = Stopwatch.StartNew();
            while (!done()) {
                Check(timer.ElapsedMilliseconds < 15000, message);
                Application.DoEvents();
                System.Threading.Thread.Sleep(10);
            }
        }
        static void Raise(Control control, string name) {
            control.GetType().GetMethod(name, BindingFlags.Instance | BindingFlags.NonPublic).Invoke(control, new object[] { EventArgs.Empty });
        }
        static LauncherForm Open(bool settings = false) {
            var form = new LauncherForm(false, settings);
            var handle = form.Handle;
            Check(!Button(form, "Play").Enabled, "Play must wait for the shell check.");
            Raise(form, "OnShown");
            return form;
        }
        static Button Button(Form form, string name) {
            return form.Controls.OfType<Button>().Single(b => b.Text.EndsWith(name, StringComparison.OrdinalIgnoreCase));
        }
        static bool Status(Form form, string message) {
            return form.Controls.OfType<Label>().Any(c => c.Text.Contains(message));
        }
        static void Ready(Form form) {
            Wait(() => Button(form, "play").Enabled, "Launcher did not become ready.");
        }
        static void Countdown(Form form) {
            Ready(form);
            Check(Status(form, "Starting in 5 seconds") && form.CancelButton == Button(form, "Cancel"), "No five-second countdown.");
            Check(Button(form, "play").Enabled && Button(form, "scan").Enabled, "Actions disabled while counting down.");
        }

        static void Exercise() {
            var saved = Path.Combine(AppDirectory, "install-path.txt");
            var build = Path.Combine(DefaultGameDirectory, "build-1-1234567890abcdef");
            var menu = @"Programs\Rush & Revenue Online Settings.lnk";
            var desktop = @"DesktopDirectory\Rush & Revenue Online.lnk";
            var play = @"Programs\Rush & Revenue Online.lnk";
            var shell = Path.Combine(DefaultGameDirectory, "RRO-Launcher.exe");
            using (var first = Open()) {
                Ready(first);
                Check(Button(first, "play").Text == "Install & play" && !Button(first, "scan").Enabled, "First run must offer installation.");
                Check(!File.Exists(saved) && !File.Exists("actions"), "First run silently launched.");
                Raise(Button(first, "play"), "OnClick");
                Ready(first);
                Check(File.ReadAllText(saved) == DefaultGameDirectory && File.Exists(play) && File.Exists(desktop), "Manual install did not save the path or shortcuts.");
            }
            Directory.CreateDirectory(Path.Combine(build, "game"));
            File.WriteAllText(Path.Combine(DefaultGameDirectory, "current.txt"), Path.GetFileName(build));
            File.WriteAllText(Path.Combine(build, "installed.ok"), "ok");
            File.WriteAllText(Path.Combine(build, "godot.exe"), "");
            File.WriteAllText(Path.Combine(build, "THIRD_PARTY_NOTICES.md"), "test");
            using (var damaged = Open()) {
                Ready(damaged);
                Check(Button(damaged, "scan").Enabled && File.ReadAllText("actions") == "P", "Interrupted install must wait for repair.");
            }
            File.WriteAllText(Path.Combine(build, @"game\project.godot"), "");
            File.Delete(saved);
            using (var noSavedPath = Open()) {
                Ready(noSavedPath);
                Check(File.ReadAllText("actions") == "P", "A default folder without a saved choice must wait for Play.");
            }
            File.WriteAllText(saved, DefaultGameDirectory);
            File.Delete(menu);
            File.WriteAllText(shell, "old");
            var unchanged = new DateTime(2015, 1, 1, 0, 0, 0, DateTimeKind.Utc);
            foreach (string path in new[] { desktop, play, saved }) File.SetLastWriteTimeUtc(path, unchanged);
            File.WriteAllText("hold-update", "");
            using (var auto = Open()) {
                Wait(() => Status(auto, "Installing"), "No game update before countdown.");
                Check(auto.CancelButton == null && !Button(auto, "play").Enabled && !Button(auto, "scan").Enabled,
                    "The countdown or Play was available during installation.");
                var elapsed = Stopwatch.StartNew();
                File.Delete("hold-update");
                Countdown(auto);
                Check(File.ReadAllText("actions") == "P", "Automatic launch started too early.");
                Wait(() => !Status(auto, "Starting in 5 seconds"), "Countdown did not advance.");
                Check(Status(auto, "Starting in ") && File.ReadAllText("actions") == "P", "Countdown lost its next tick.");
                Wait(() => auto.IsDisposed, "A successful automatic session should close.");
                Check(elapsed.ElapsedMilliseconds >= 5000, "Automatic launch skipped the countdown.");
                Check(File.ReadAllText("actions") == "PP", "Auto launch did not enter play mode.");
                Check(File.ReadAllText("checks") == "UU", "Automatic launch checked for updates twice.");
            }
            Check(File.Exists(menu) && File.ReadAllBytes(shell).SequenceEqual(File.ReadAllBytes(Application.ExecutablePath)), "Existing installation did not gain the updated launcher.");
            dynamic wsh = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell"));
            dynamic link = wsh.CreateShortcut(Path.GetFullPath(menu));
            Check(link.Arguments == "--settings" && link.TargetPath == shell, "Settings shortcut must open the stable launcher in settings mode.");
            File.SetLastWriteTimeUtc(menu, unchanged);
            using (var options = Open(true)) {
                Ready(options);
                Check(options.CancelButton == null && Button(options, "Credits").Enabled && File.ReadAllText("actions") == "PP", "Settings should not launch the game.");
                foreach (string path in new[] { desktop, play, saved, menu })
                    Check(File.GetLastWriteTimeUtc(path) == unchanged, "Automatic start rewrote " + path);
                var toggle = options.Controls.OfType<CheckBox>().Single(c => c.Text.Contains("automatically"));
                Raise(toggle, "OnClick");
                File.WriteAllText("hold", "");
                Raise(Button(options, "scan"), "OnClick");
                Wait(() => Status(options, "Repairing"), "Scan progress was not displayed.");
                Check(!Button(options, "play").Enabled && !toggle.Enabled, "Scan allowed conflicting edits.");
                options.Close();
                Check(!options.IsDisposed, "Closing interrupted a scan.");
                File.Delete("hold");
                Ready(options);
                Check(Status(options, "scan complete") && File.ReadAllText("actions") == "PPS", "A scan must stay in the launcher without starting a game.");
            }
            using (var optedOut = Open()) {
                Ready(optedOut);
                Check(optedOut.CancelButton == null && File.ReadAllText("actions") == "PPS", "The auto launch opt-out was lost.");
                File.WriteAllText("fail", "");
                Raise(Button(optedOut, "scan"), "OnClick");
                Ready(optedOut);
                Check(Status(optedOut, "scan failed. Check game & index.") && !Status(optedOut, "CLIXML"), "Show a useful error before retry.");
                File.Delete("fail");
                Raise(Button(optedOut, "play"), "OnClick");
                Ready(optedOut);
                Check(File.ReadAllText("actions") == "PPSSP" && Status(optedOut, "play again"), "Manual Play after scan failed.");
                Raise(optedOut.Controls.OfType<CheckBox>().Single(c => c.Text.Contains("automatically")), "OnClick");
            }
            using (var cancel = Open()) {
                Countdown(cancel);
                Raise(Button(cancel, "Cancel"), "OnClick");
                Check(cancel.CancelButton == null && Status(cancel, "canceled") && !cancel.IsDisposed, "Cancel must stay in the launcher.");
            }
            using (var changed = Open()) {
                Countdown(changed);
                changed.Controls.OfType<TextBox>().Single().Text += " different";
                Check(changed.CancelButton == null && Button(changed, "play").Text == "Install & play", "Editing the folder left auto launch armed.");
            }
            using (var toggled = Open()) {
                Countdown(toggled);
                var opt = toggled.Controls.OfType<CheckBox>().Single(c => c.Text.Contains("automatically"));
                Raise(opt, "OnClick");
                Check(toggled.CancelButton == null && !opt.Checked, "Disabling automatic launch did not stop the timer.");
                Raise(opt, "OnClick");
                Check(toggled.CancelButton == null && opt.Checked, "Re-enabling must apply to the next launch.");
            }
            using (var closed = Open()) {
                Countdown(closed);
                closed.Close();
                Check(closed.IsDisposed, "Closing during the countdown must be safe.");
            }
            using (var repair = Open()) {
                Countdown(repair);
                Raise(Button(repair, "scan"), "OnClick");
                Ready(repair);
                Check(repair.CancelButton == null && File.ReadAllText("actions") == "PPSSPS", "Repair did not replace automatic launch.");
            }
            using (var skip = Open()) {
                Countdown(skip);
                string checks = File.ReadAllText("checks");
                Raise(Button(skip, "play"), "OnClick");
                Check(skip.CancelButton == null && !Button(skip, "play").Enabled, "Play did not immediately release the prepared game.");
                Wait(() => skip.IsDisposed, "Play did not start the client during countdown.");
                Check(File.ReadAllText("actions") == "PPSSPSP", "Play during countdown started more than one session.");
                Check(File.ReadAllText("checks") == checks, "Play repeated the update check.");
            }
            File.WriteAllText("fail-update", "");
            using (var failedUpdate = Open()) {
                Ready(failedUpdate);
                Check(failedUpdate.CancelButton == null && Status(failedUpdate, "Update failed") && Button(failedUpdate, "scan").Enabled,
                    "Failed preparation must allow retry without a countdown.");
                Check(File.ReadAllText("actions") == "PPSSPSP", "Failed update started a game.");
            }
            File.Delete("fail-update");
            File.WriteAllText("fail", "");
            using (var failed = Open()) {
                Countdown(failed);
                Wait(() => Status(failed, "error"), "Timed automatic launch did not report errors.");
                Check(File.ReadAllText("actions") == "PPSSPSPP", "A canceled countdown launched the game later.");
                Check(Status(failed, "error") && Button(failed, "scan").Enabled, "Failed auto start must offer repair and retry.");
                File.Delete("fail");
                File.WriteAllText("hold", "");
                var start = typeof(LauncherForm).GetMethod("StartClient", BindingFlags.Instance | BindingFlags.NonPublic);
                var session = (Task)start.Invoke(failed, new object[] { false, false });
                Wait(() => Status(failed, "Launching Rush"), "Missing game launch progress.");
                failed.Close();
                Check(failed.IsDisposed, "A running session should allow the launcher to close.");
                File.Delete("hold");
                Wait(() => session.IsCompleted, "Closed session did not return.");
                session.GetAwaiter().GetResult();
            }
            using (var later = Open()) {
                Countdown(later);
                Raise(Button(later, "Cancel"), "OnClick");
                string checks = File.ReadAllText("checks");
                Raise(Button(later, "play"), "OnClick");
                Ready(later);
                Check(File.ReadAllText("checks") == checks && Status(later, "play again"), "Play after Cancel must reuse the prepared client.");
            }
            // Stand in only for Godot. Fail before a log opens, then from the log,
            // then after device startup. The last case must clear the driver warning.
            File.Copy(Application.ExecutablePath, Path.Combine(build, "godot.exe"), true);
            using (var warning = Open(true)) {
                Ready(warning);
                foreach (var scenario in new[] { "missing", "unsupported", "started" }) {
                    driverCase = scenario;
                    Raise(Button(warning, "play"), "OnClick");
                    Ready(warning);
                    string expected = scenario == "started" ? "See client-launch.log for details." : "Vulkan required. Update your graphics driver.";
                    var label = warning.Controls.OfType<Label>().Single(c => c.Text.StartsWith("Game stopped"));
                    Check(label.Text.EndsWith(expected), scenario + " reported " + label.Text);
                    var size = TextRenderer.MeasureText(label.Text, label.Font, new Size(label.Width, 0),
                        TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix);
                    Check(size.Height <= label.Height && Button(warning, "scan").Enabled, "Clipped warning or retry unavailable.");
                }
                Check(File.ReadAllLines(Path.Combine(build, "engine-attempts")).SequenceEqual(new[] { "missing", "unsupported", "started" }),
                    "A driver error triggered an extra launch.");
                driverCase = null;
            }
            ShellUpdate.Update = Application.ExecutablePath;
            ShellUpdate.Resume.Reset();
            using (var pending = new LauncherForm()) {
                var handle = pending.Handle;
                var check = typeof(LauncherForm).GetMethod("CheckShell", BindingFlags.Instance | BindingFlags.NonPublic);
                var checking = (Task)check.Invoke(pending, null);
                pending.Close();
                ShellUpdate.Resume.Set();
                Wait(() => checking.IsCompleted, "Closing during a shell check did not return.");
                checking.GetAwaiter().GetResult();
                Check(!File.Exists("handoff"), "Closing during a check restarted the shell.");
            }
            using (var updated = Open(true)) {
                Wait(() => updated.IsDisposed && File.Exists("handoff"), "Updated shell was not started.");
                Check(File.ReadAllText("handoff") == "--settings", "Shell refresh lost the requested settings mode.");
            }
        }

        [STAThread]
        static int Main(string[] args) {
            try {
                if (args.Contains("--path")) {
                    string scenario = System.Environment.GetEnvironmentVariable("TEST_DRIVER");
                    Check(args.Length == 8 && args[2] == "--rendering-method" && args[3] == "forward_plus" &&
                        args[4] == "--rendering-driver" && args[5] == "vulkan" && args[6] == "--log-file", "Non-Vulkan startup");
                    File.AppendAllText("engine-attempts", scenario + Environment.NewLine);
                    if (scenario == "missing") Console.Error.WriteLine("Cannot find a compatible Vulkan installable client driver (ICD).");
                    else if (scenario == "unsupported") File.WriteAllText(args[7],
                        "Your GPU (test) does not support the following features which are required to use Vulkan-based renderers in Godot:");
                    else {
                        File.WriteAllText(args[7], "Vulkan 1.4.357 - Forward+ - Streamline - Using Device #0: NVIDIA");
                        Console.Error.WriteLine("VK_ERROR_DEVICE_LOST");
                    }
                    return 9;
                }
                if (args.Contains("--updater")) {
                    bool scan = System.Environment.GetEnvironmentVariable("RRO_FULL_SCAN") == "1";
                    bool wait = System.Environment.GetEnvironmentVariable("RRO_WAIT_FOR_PLAY") == "1";
                    Check(!scan || !wait, "A full scan must not arm the countdown.");
                    File.AppendAllText("checks", "U");
                    if (wait) {
                        Console.WriteLine("Installing game files...");
                        Wait(() => !File.Exists("hold-update"), "Update hold timeout");
                        if (File.Exists("fail-update")) { Console.Error.WriteLine("Update failed"); return 3; }
                        Console.WriteLine("RRO_CLIENT_READY");
                        if (Console.ReadLine() != "PLAY") return 0;
                    }
                    File.AppendAllText("actions", scan ? "S" : "P");
                    Console.WriteLine(scan ? "Repairing" : "Launching Rush & Revenue Online...");
                    Wait(() => !File.Exists("hold"), "Hold timeout");
                    if (!File.Exists("fail")) return 0;
                    Console.Error.WriteLine("#< CLIXML");
                    Console.Error.WriteLine("<Objs Version=\"1.1.0.1\"><S S=\"Error\">Check game &amp; index._x000D__x000A_</S></Objs>");
                    return 3;
                }
                if (!args.Contains("--harness")) {
                    File.WriteAllText("handoff.tmp", string.Join(" ", args));
                    File.Move("handoff.tmp", "handoff");
                    return 0;
                }
                Exercise();
                return 0;
            } catch (Exception e) { File.WriteAllText("failure.txt", e.ToString()); return 1; }
        }
    }
`;
