<#
.SYNOPSIS
  Installs or updates flutter-toolkit for the current user.
.DESCRIPTION
  Needs Git and Dart (part of Flutter) on PATH. Changes no system settings; if
  the install folder is not on PATH, it prints the command that adds it.
.PARAMETER Ref
  Git branch, tag or commit to install.
.PARAMETER Source
  Git URL, or the path of a local copy of the repository.
#>
[CmdletBinding()]
param(
    [string]$Ref = 'main',
    [string]$Source = 'https://github.com/PushparajManickam/flutter_devops_toolkit.git'
)

$ErrorActionPreference = 'Stop'

foreach ($tool in 'git', 'dart') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "$tool is not on PATH. Install it first: see docs/installation.md."
    }
}

if (Test-Path -LiteralPath $Source) {
    & dart pub global activate --source path $Source
} else {
    & dart pub global activate --source git $Source --git-ref $Ref
}
if ($LASTEXITCODE -ne 0) { throw "Installation failed with exit code $LASTEXITCODE." }

$cache = if ($env:PUB_CACHE) { $env:PUB_CACHE } else { Join-Path $env:LOCALAPPDATA 'Pub\Cache' }
$bin = Join-Path $cache 'bin'
& (Join-Path $bin 'flutter-toolkit.bat') --version
if ($LASTEXITCODE -ne 0) { throw 'The installed command does not start.' }

if (($env:Path -split ';').TrimEnd('\') -notcontains $bin) {
    Write-Host ''
    Write-Host 'Add the command to your PATH, then open a new terminal:'
    Write-Host "  [Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ';$bin', 'User')"
}
