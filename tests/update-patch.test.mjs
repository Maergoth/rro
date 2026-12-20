import test from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { deflateRawSync, gzipSync } from "node:zlib";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, readdirSync, rmSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";

const sha = data => createHash("sha256").update(data).digest("hex");

// Exercise the shipped Windows PowerShell interpreter. Only network I/O is
// replaced. The real ZIP/offset checks also run in check-share-windows.py.
for (const kind of ["Client", "Server"]) test("Windows " + kind + " patches across releases and retires only verified files",
  { skip:process.platform !== "win32" }, t => {
    const scratch = mkdtempSync(join(tmpdir(), "rro patch "));
    t.after(() => rmSync(scratch, {recursive:true, force:true, maxRetries:5}));
    const root = join(scratch, "RushRevenue", kind);
    const old = "build-1-1111111111111111";
    const exe = kind === "Client" ? "godot.exe" : "node.exe";
    const script = kind === "Client" ? "game/project.godot" : "app/index.js";
    const stamp = "rro-release.json";
    const data = Buffer.alloc(256 * 1024, 37);
    mkdirSync(join(root, old, script, ".."), {recursive:true});
    writeFileSync(join(root, "current.txt"), old);
    writeFileSync(join(root, old, exe), data);
    writeFileSync(join(root, old, script), "old");
    writeFileSync(join(root, old, stamp), "old");
    writeFileSync(join(root, old, "installed.ok"), [exe, script.split("/")[0], script.replace("/", "\\"), stamp].join("\r\n"));
    const interrupted = ".install-" + "a".repeat(32);
    const unrelated = ".install-" + "b".repeat(32);
    for (const name of [interrupted, unrelated]) {
      mkdirSync(join(root, name));
      writeFileSync(join(root, name, "download.zip"), "partial");
    }
    writeFileSync(join(root, interrupted, "pending.rro"), kind + "/" + interrupted);
    const files = [], chunks = [];
    let length = 0;
    for (const [path, bytes, method] of [[exe, data, 0], [script, Buffer.from("new"), 8],
        [stamp, Buffer.from("current"), 0], ["licenses/empty.txt", Buffer.alloc(0), 0]]) {
      const blob = method === 8 ? deflateRawSync(bytes) : bytes;
      chunks.push(Buffer.alloc(64), blob);
      files.push({path, sha:sha(bytes), offset:length + 64, size:bytes.length, compressed:blob.length, method});
      length += 64 + blob.length;
    }
    const archive = Buffer.concat(chunks);
    const digest = sha(archive);
    const index = gzipSync(JSON.stringify({format:1, digest, length, files}));
    writeFileSync(join(scratch, "parts"), archive);
    writeFileSync(join(scratch, "index"), index);
    const runner = String.raw`
      $ErrorActionPreference='Stop'
      $env:PSModulePath=Join-Path $PSHOME 'Modules'
      # The Windows runner may use a short profile path. Compare normalized
      # installation paths, including a dot segment on machines without 8.3.
      $fixture=[IO.Path]::GetFullPath($env:LOCALAPPDATA)
      $env:LOCALAPPDATA=Join-Path $env:LOCALAPPDATA '.'
      $url='https://github.com/Maergoth/rro/releases/download/fixture/'
      $release=@{published_at='2026-12-20';assets=foreach ($kind in 'Client','Server'){
        foreach ($ext in 'zip','index.gz'){
          $filename="RRO-$kind-Windows.$ext"
          $hash=if ($ext -eq 'zip') {$env:ZIP_HASH} else {$env:INDEX_HASH}
          [pscustomobject]@{name=$filename;id=99;state='uploaded';size=[long]$env:ZIP_LENGTH;digest="sha256:$hash";browser_download_url=$url+$filename}
        }
      }}
      . .\tools\three\share-update.ps1 -PinnedRelease $release
      if ($root -ne [IO.Path]::GetFullPath($env:RRO_TEST_EXPECTED)) { throw "Unexpected installation root $root" }
      $script:downloads=0
      function Invoke-WebRequest([switch]$UseBasicParsing,$Uri,$OutFile,$TimeoutSec) {
        if (!$Uri.EndsWith('.index.gz')) {throw 'Attempted a full download'}
        [IO.File]::Copy((Join-Path $fixture 'index'),$OutFile)
        if ($script:mode -eq 'bad index') { [IO.File]::AppendAllText($OutFile,'bad') }
      }
      function Read-PackageRange([ref]$url,[long]$first,[long]$last,[long]$length,$stream) {
        if ($first -lt 262144) { throw 'Redownloaded unchanged data' }
        $script:downloads++
        $data=[IO.File]::ReadAllBytes((Join-Path $fixture 'parts'))
        if ($script:mode -eq 'broken') { $last-- }
        if ($script:mode -eq 'corrupt') { $data[$last]=44 }
        $stream.Write($data,$first,$last-$first+1)
      }
      $before=Get-CachedInstall
      foreach ($script:mode in 'bad index','broken','corrupt') {
        if ((Install-Latest) -ne $before -or (Get-CachedInstall) -ne $before) {throw 'Lost recovery build'}
      }
      $script:mode='success'
      $installed=Install-Latest
      if ($installed -eq $before -or (Install-Latest) -ne $installed -or $script:downloads -ne 3) { throw 'Unexpected range count or install' }
      Confirm-Install $installed
    `;
    const run = spawnSync("powershell.exe", ["-NoProfile","-NonInteractive","-Command",runner], {
      windowsHide:true, encoding:"utf8", timeout:150000,
      env:{...process.env, RRO_KIND:kind, LOCALAPPDATA:scratch, RRO_TEST_EXPECTED:root, RRO_CLIENT_ROOT:"", RRO_UPDATE_LIBRARY:"1",
        RRO_INITIAL_TAG:"playtest-0-1", RRO_INITIAL_DIGEST:"", ZIP_HASH:digest, INDEX_HASH:sha(index), ZIP_LENGTH:String(length)}
    });
    assert.ifError(run.error);
    assert.equal(run.status, 0, run.stdout + run.stderr);
    const active = readFileSync(join(root,"current.txt"),"utf8").trim();
    assert.deepEqual(readdirSync(root).filter(p=>p.startsWith("build-")), [active]);
    assert.deepEqual(readdirSync(root).filter(p=>p.startsWith(".install-")), [unrelated]);
    assert.equal(existsSync(join(root, active, "licenses/empty.txt")), true);
    assert.equal(readFileSync(join(root, active, script),"utf8"), "new");
    assert.equal(readFileSync(join(root, active, stamp),"utf8"), "current");
    assert.equal(sha(readFileSync(join(root, active, exe))), sha(data));
  });
