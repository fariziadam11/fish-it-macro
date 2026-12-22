# Rilis versi baru: naikkan APP_VERSION di fishit_autodecline.ahk, lalu jalankan .\release.ps1 "catatan perubahan"
param([string]$Notes = "Update")
$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true
Set-Location $PSScriptRoot

$ahk = "$env:LOCALAPPDATA\Programs\AutoHotkey"
$src = "$PSScriptRoot\fishit_autodecline.ahk"
$exe = "$PSScriptRoot\fishit_autodecline.exe"
if ((Get-Content $src -Raw) -notmatch 'APP_VERSION := "([\d.]+)"') { throw "APP_VERSION tidak ditemukan" }
$tag = "v$($Matches[1])"
if (git tag --list $tag) { throw "$tag sudah pernah dirilis. Naikkan APP_VERSION dulu." }

$build = Start-Process "$ahk\Compiler\Ahk2Exe.exe" "/in `"$src`" /out `"$exe`" /base `"$ahk\v2\AutoHotkey32.exe`" /silent" -Wait -PassThru
if ($build.ExitCode) { throw "Compile gagal ($($build.ExitCode))" }
$test = Start-Process $exe "/selftest" -Wait -PassThru
if ($test.ExitCode) { throw "Self-test gagal" }

git add -A
if (git status --porcelain) { git commit -m "$tag - $Notes" }
git push origin HEAD
gh release create $tag $exe --title $tag --notes $Notes --target (git rev-parse HEAD)
git fetch --tags
