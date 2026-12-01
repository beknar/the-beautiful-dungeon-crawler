<#
.SYNOPSIS
  Runs the balance simulation or the boss grid split across this machine and the Linux hosts in
  tools/sim_hosts.json, then merges the parts here.

.DESCRIPTION
  Seeds 0..Seeds-1 are split evenly over every process slot (local_jobs here plus each host's
  jobs). Each slot runs one Godot process over its own seed range and writes a part file. Host
  parts are copied back and merged with tools/merge_balance_sim.gd or tools/boss_grid.gd --merge.
  The merge refuses parts made from different data/balance.json, data/monsters.json or src/sim/ code, so run with
  -Sync (or tools/remote_setup.ps1) after any change.
  Linux and Windows agree to about 15 significant digits, so a merged report from mixed machines
  matches a single-machine run in every count, but not byte for byte.

.EXAMPLE
  powershell -File tools/distributed_sim.ps1 -Tool balance -Seeds 40 -Sync
  powershell -File tools/distributed_sim.ps1 -Tool grid -Seeds 40 -Hp 0.9,1,1.1 -Dmg 0.9,1,1.1 -Reps 4
#>
param(
    [ValidateSet('balance', 'grid')][string]$Tool = 'balance',
    [int]$Seeds = 40,
    [string[]]$Hp = @('0.9,1,1.1'),   # string[] so both "-Hp 0.9,1,1.1" forms (-File or &) work
    [string[]]$Dmg = @('0.9,1,1.1'),
    [int]$Reps = 4,
    [int]$TimeoutSec = 3600,
    [switch]$Sync,
    [string]$Config = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if ($Config -eq '') { $Config = Join-Path $PSScriptRoot 'sim_hosts.json' }
$cfg = Get-Content $Config -Raw | ConvertFrom-Json
$godot = [Environment]::GetEnvironmentVariable('GODOT', 'User')
if (-not $godot) { $godot = $env:GODOT }
if (-not $godot) { throw 'Set the GODOT environment variable to the Godot console executable.' }
$env:GODOT_AI_DISABLE_TELEMETRY = 'true'
$sshOpts = @('-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10')

if ($Sync) {
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'remote_setup.ps1') -Config $Config
    if ($LASTEXITCODE -ne 0) { throw "remote_setup.ps1 failed ($LASTEXITCODE); not running on stale hosts" }
}

if ($Tool -eq 'balance') {
    $script = 'res://tools/run_balance_sim.gd'; $partDir = 'reports/parts'; $ext = 'part'; $extra = @()
} else {
    $script = 'res://tools/boss_grid.gd'; $partDir = 'reports/grid_parts'; $ext = 'json'
    $extra = @("--hp=$($Hp -join ',')", "--dmg=$($Dmg -join ',')", "--reps=$Reps")
}

# Slots: one per process, local first, then each host.
$slots = @()
for ($i = 0; $i -lt [int]$cfg.local_jobs; $i++) { $slots += [pscustomobject]@{ where = 'local'; host = $null } }
foreach ($h in $cfg.hosts) { for ($i = 0; $i -lt [int]$h.jobs; $i++) { $slots += [pscustomobject]@{ where = $h.name; host = $h } } }
$base = [Math]::Floor($Seeds / $slots.Count); $rem = $Seeds % $slots.Count; $next = 0
foreach ($i in 0..($slots.Count - 1)) {
    $n = $base + $(if ($i -lt $rem) { 1 } else { 0 })
    $slots[$i] | Add-Member -NotePropertyName start -NotePropertyValue $next; $slots[$i] | Add-Member -NotePropertyName count -NotePropertyValue $n
    $next += $n
}
$used = @($slots | Where-Object { $_.count -gt 0 })   # @(): one slot's .Count would be its seed count
Write-Output ("{0}: {1} seeds over {2} processes ({3})" -f $Tool, $Seeds, $used.Count,
    (($used | Group-Object where | ForEach-Object { "$($_.Name) $($_.Count)" }) -join ', '))

$localDir = Join-Path $root $partDir
if (Test-Path $localDir) { Remove-Item -Recurse -Force $localDir }
New-Item -ItemType Directory -Force $localDir | Out-Null
$logDir = Join-Path ([IO.Path]::GetTempPath()) ('tbdc-dist-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $logDir | Out-Null
$sw = [Diagnostics.Stopwatch]::StartNew()
$procs = @()

# Hosts: one bash script per host starts its processes in the background and waits for them.
foreach ($h in $cfg.hosts) {
    $mine = $used | Where-Object { $_.where -eq $h.name }
    if (-not $mine) { continue }
    $lines = @('#!/bin/bash', "cd '$($h.dir)/project' || exit 1", "rm -rf $partDir ../logs && mkdir -p $partDir ../logs")
    foreach ($s in $mine) {
        $partArgs = @("--seed-start=$($s.start)", "--seeds=$($s.count)") + $extra + @("--part=$partDir/$($h.name)_$($s.start).$ext")
        $lines += "timeout $TimeoutSec ../godot/godot --headless --path . -s $script -- $($partArgs -join ' ') > ../logs/$($h.name)_$($s.start).log 2>&1 &"
    }
    $lines += 'wait'
    $sh = Join-Path $logDir "$($h.name).sh"
    [IO.File]::WriteAllText($sh, ($lines -join "`n") + "`n")
    & scp @sshOpts -q $sh "$($h.ssh):$($h.dir)/run_parts.sh"
    if ($LASTEXITCODE -ne 0) { throw "scp to $($h.name) failed" }
    $procs += Start-Process -FilePath 'ssh' -ArgumentList ($sshOpts + @($h.ssh, "bash $($h.dir)/run_parts.sh")) -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $logDir "$($h.name).out") -RedirectStandardError (Join-Path $logDir "$($h.name).err")
}
# This machine.
foreach ($s in ($used | Where-Object { $_.where -eq 'local' })) {
    $a = @('--headless', '--path', "`"$root`"", '-s', $script, '--', "--seed-start=$($s.start)", "--seeds=$($s.count)") + $extra + @("--part=$partDir/local_$($s.start).$ext")
    $procs += Start-Process -FilePath $godot -ArgumentList $a -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $logDir "local_$($s.start).out") -RedirectStandardError (Join-Path $logDir "local_$($s.start).err")
}
foreach ($p in $procs) {
    $left = [Math]::Max(1, $TimeoutSec * 1000 - $sw.ElapsedMilliseconds)
    if (-not $p.WaitForExit([int]$left)) { $p.Kill(); Write-Output "process $($p.Id) timed out and was stopped" }
}
Write-Output ("All processes finished in {0:N0} s" -f $sw.Elapsed.TotalSeconds)

foreach ($h in $cfg.hosts) {
    if (-not ($used | Where-Object { $_.where -eq $h.name })) { continue }
    & scp @sshOpts -q "$($h.ssh):$($h.dir)/project/$partDir/*.$ext" $localDir
    if ($LASTEXITCODE -ne 0) { Write-Output "Warning: copying parts from $($h.name) failed" }
}
$got = (Get-ChildItem $localDir -Filter "*.$ext").Count
Write-Output "Parts collected: $got of $($used.Count)"
if ($got -ne $used.Count) { Write-Output "Some parts are missing; see the logs in $logDir and <dir>/logs on each host"; exit 1 }

if ($Tool -eq 'balance') { $m = @('-s', 'res://tools/merge_balance_sim.gd', '--', "--dir=$partDir") }
else { $m = @('-s', 'res://tools/boss_grid.gd', '--', "--merge=$partDir") }
$mp = Start-Process -FilePath $godot -ArgumentList (@('--headless', '--path', "`"$root`"") + $m) -NoNewWindow -PassThru `
    -RedirectStandardOutput (Join-Path $logDir 'merge.out') -RedirectStandardError (Join-Path $logDir 'merge.err')
$null = $mp.Handle   # PS 5.1: without touching Handle, ExitCode stays empty
if (-not $mp.WaitForExit(300000)) { $mp.Kill(); throw 'merge timed out' }
Get-Content (Join-Path $logDir 'merge.out') | Where-Object { $_ -match 'Merged|Boss grid|careful:|typical:|careless:' }
Get-Content (Join-Path $logDir 'merge.err')
if ($mp.ExitCode -ne 0) { Write-Output "The merge failed (exit $($mp.ExitCode)); logs kept in $logDir"; exit 1 }
Remove-Item -Recurse -Force $logDir
