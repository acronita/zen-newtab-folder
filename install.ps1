<#
  Installs (or removes with -Uninstall) zen-newtab-folder for Zen Browser on Windows.
  -ZenDir      Zen install folder (auto-detected)
  -ProfileDir  profile folder (default: the default profile in profiles.ini)
#>
param(
  [string]$ZenDir,
  [string]$ProfileDir,
  [switch]$Uninstall
)
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot
$scriptName = "newtab-in-folder.uc.js"

function Wait-Exit($code) { Read-Host "Press Enter to exit" | Out-Null; exit $code }
function Fail($msg) { Write-Host $msg -ForegroundColor Red; Wait-Exit 1 }

function Find-ZenDir {
  foreach ($key in "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\zen.exe",
                   "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\zen.exe") {
    $exe = (Get-ItemProperty $key -ErrorAction SilentlyContinue).'(default)'
    if ($exe -and (Test-Path $exe)) { return Split-Path $exe.Trim('"') }
  }
  foreach ($d in "$env:ProgramFiles\Zen Browser", "$env:LOCALAPPDATA\Programs\Zen Browser") {
    if (Test-Path "$d\zen.exe") { return $d }
  }
  return $null
}

function Find-Profile {
  $root = "$env:APPDATA\zen"
  $ini = Get-Content "$root\profiles.ini" -ErrorAction SilentlyContinue
  if (-not $ini) { return $null }
  # The install's profile ([Install...] Default=...), else the profile marked Default=1.
  $path = ($ini | Where-Object { $_ -match '^Default=(?!1$)(.+)' } | Select-Object -First 1) -replace '^Default=', ''
  if (-not $path) {
    $section = $null; $cur = @{}
    foreach ($line in $ini + "[end]") {
      if ($line -match '^\[') { if ($cur.Default -eq '1') { $section = $cur; break }; $cur = @{}; continue }
      if ($line -match '^(\w+)=(.*)$') { $cur[$Matches[1]] = $Matches[2] }
    }
    if ($section) { $path = $section.Path }
  }
  if (-not $path) { return $null }
  $path = $path -replace '/', '\'
  if ([IO.Path]::IsPathRooted($path)) { return $path }
  return Join-Path $root $path
}

if (-not $ZenDir) { $ZenDir = Find-ZenDir }
if (-not $ZenDir -or -not (Test-Path "$ZenDir\zen.exe")) { Fail "Zen not found. Pass -ZenDir `"C:\path\to\Zen`"." }
if (-not $ProfileDir) { $ProfileDir = Find-Profile }
if (-not $ProfileDir -or -not (Test-Path $ProfileDir)) { Fail "Zen profile not found. Pass -ProfileDir `"...\zen\Profiles\xxxx`"." }

# Writing to the Zen folder usually needs admin rights.
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$probe = Join-Path $ZenDir ".write-test"
$canWrite = $true
try { [IO.File]::WriteAllText($probe, ""); Remove-Item $probe } catch { $canWrite = $false }
if (-not $canWrite -and -not $isAdmin) {
  $argList = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$PSCommandPath`"",
               "-ZenDir", "`"$ZenDir`"", "-ProfileDir", "`"$ProfileDir`"")
  if ($Uninstall) { $argList += "-Uninstall" }
  Start-Process powershell -Verb RunAs -ArgumentList $argList -Wait
  exit
}

$cfg = Join-Path $ZenDir "config.cfg"
$autoconfig = Join-Path $ZenDir "defaults\pref\autoconfig.js"
$jsDir = Join-Path $ProfileDir "chrome\JS"
$isOurs = { param($f) (Test-Path $f) -and (Select-String -Quiet -Path $f -Pattern "zenucjs") }

if (Get-Process zen -ErrorAction SilentlyContinue) {
  Write-Host "Close Zen before continuing." -ForegroundColor Yellow
  Read-Host "Press Enter once it is closed" | Out-Null
}

Write-Host "Zen:     $ZenDir"
Write-Host "Profile: $ProfileDir"

if ($Uninstall) {
  if (& $isOurs $cfg) {
    Remove-Item $cfg, $autoconfig -ErrorAction SilentlyContinue
  } elseif (Test-Path $cfg) {
    Write-Host "config.cfg belongs to another loader (Sine/fx-autoconfig?); left in place." -ForegroundColor Yellow
  }
  foreach ($f in $scriptName, "chrome.manifest", "loader.log") {
    Remove-Item (Join-Path $jsDir $f) -ErrorAction SilentlyContinue
  }
  Write-Host "Uninstalled." -ForegroundColor Green
  Wait-Exit 0
}

# Never overwrite another loader (Sine, fx-autoconfig, ...).
if ((Test-Path $cfg) -and -not (& $isOurs $cfg)) {
  Fail ("$ZenDir already has a config.cfg from another loader (probably Sine or fx-autoconfig).`n" +
        "Installing would break it. Sine users may look at this Sine mod (untested here, use at your own risk):`n" +
        "https://github.com/mateusz-pietras/zen-newtab-in-folder")
}

Copy-Item "$here\loader\config.cfg" $cfg -Force
Copy-Item "$here\loader\defaults\pref\autoconfig.js" $autoconfig -Force
New-Item -ItemType Directory -Force $jsDir | Out-Null
Copy-Item "$here\chrome\JS\$scriptName" $jsDir -Force
Write-Host "Installed. Start Zen." -ForegroundColor Green
Wait-Exit 0
