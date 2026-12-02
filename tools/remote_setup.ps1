<#
.SYNOPSIS
  Sets up (or refreshes) the Linux simulation hosts listed in tools/sim_hosts.json.

.DESCRIPTION
  -InstallGodot: copies the Godot Linux zip given by -GodotZip to each host, unpacks it into
  <dir>/godot/ and links <dir>/godot/godot to the binary. Verify the zip's SHA-512 against the
  release's SHA512-SUMS.txt before using it.
  Always: packs the project's working tree (tracked files plus untracked, non-ignored ones; no
  .godot/ cache, no reports/ part folders), copies it to <dir>/project on each host (keeping that
  host's .godot import cache), and runs a headless --import there.
  Needs ssh/scp with key-based login, and tar.exe (built into Windows 10+).

.EXAMPLE
  powershell -File tools/remote_setup.ps1 -InstallGodot -GodotZip C:\dl\Godot_v4.7.2-stable_linux.x86_64.zip
  powershell -File tools/remote_setup.ps1          # after code or data changes: sync and re-import only
#>
param(
    [switch]$InstallGodot,
    [string]$GodotZip = '',
    [string]$Config = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if ($Config -eq '') { $Config = Join-Path $PSScriptRoot 'sim_hosts.json' }
$cfg = Get-Content $Config -Raw | ConvertFrom-Json
$ssh = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10')

function Invoke-Remote([string]$target, [string]$command) {
    & ssh @ssh $target $command
    if ($LASTEXITCODE -ne 0) { throw "ssh $target failed ($LASTEXITCODE): $command" }
}

# Pack the working tree.
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('tbdc-sync-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $tmp | Out-Null
$list = Join-Path $tmp 'files.txt'
$tarball = Join-Path $tmp 'project.tar'
Push-Location $root
try {
    $files = git ls-files -co --exclude-standard | Where-Object { $_ -notmatch '^reports/(parts|grid_parts)/' -and (Test-Path -LiteralPath $_ -PathType Leaf) }
    [IO.File]::WriteAllLines($list, [string[]]$files)
    # Windows' bsdtar: Git for Windows' GNU tar would read "C:\..." as a remote host.
    & (Join-Path $env:SystemRoot 'System32\tar.exe') -cf $tarball -T $list
    if ($LASTEXITCODE -ne 0) { throw 'tar failed' }
} finally { Pop-Location }
Write-Output ("Packed {0} files ({1:N1} MB)" -f $files.Count, ((Get-Item $tarball).Length / 1MB))

foreach ($h in $cfg.hosts) {
    $d = $h.dir
    Write-Output "== $($h.name) ($($h.ssh)) -> $d"
    Invoke-Remote $h.ssh "mkdir -p '$d/godot'"
    if ($InstallGodot) {
        if (-not (Test-Path $GodotZip)) { throw "-GodotZip not found: $GodotZip" }
        & scp @ssh -q $GodotZip "$($h.ssh):$d/godot/godot.zip"
        if ($LASTEXITCODE -ne 0) { throw "scp to $($h.name) failed" }
        Invoke-Remote $h.ssh "cd '$d/godot' && { if command -v unzip >/dev/null; then unzip -o -q godot.zip; else python3 -m zipfile -e godot.zip .; fi; } && rm godot.zip && bin=`$(ls Godot_v*_linux.x86_64 | head -1) && chmod +x `"`$bin`" && ln -sf `"`$bin`" godot && ./godot --version"
    }
    & scp @ssh -q $tarball "$($h.ssh):$d/project.tar"
    if ($LASTEXITCODE -ne 0) { throw "scp to $($h.name) failed" }
    # Fresh copy of the project, keeping the host's import cache.
    Invoke-Remote $h.ssh ("cd '$d' && rm -rf project.new && mkdir project.new && tar -xf project.tar -C project.new && rm project.tar " +
        "&& if [ -d project/.godot ]; then mv project/.godot project.new/; fi && rm -rf project && mv project.new project " +
        "&& rm -f import.log && timeout 300 ./godot/godot --headless --path project --import > import.log 2>&1; " +
        "rc=`$?; tail -n 1 import.log 2>/dev/null; exit `$rc")   # any failed step fails the host
}
Remove-Item -Recurse -Force $tmp
Write-Output 'Hosts are ready.'
