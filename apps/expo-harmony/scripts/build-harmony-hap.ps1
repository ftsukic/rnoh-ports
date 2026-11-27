param(
    [switch]$RefreshOnly
)

$ErrorActionPreference = 'Stop'

function Get-Sha256([string]$Path) {
    $fileStream = [IO.File]::OpenRead($Path)
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($algorithm.ComputeHash($fileStream))).Replace('-', '')
    } finally {
        $fileStream.Dispose()
        $algorithm.Dispose()
    }
}

$harmonyRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../harmony'))
$harPath = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../node_modules/@ftsukic/rnoh-keyboard-insets/harmony/keyboard_insets.har'))
$ohpmCachePath = Join-Path $harmonyRoot 'oh_modules/.ohpm'
$packageLinkPath = Join-Path $harmonyRoot 'oh_modules/@ftsukic/rnoh-keyboard-insets'

if (-not (Test-Path -LiteralPath $harPath)) {
    throw "Workspace keyboard HAR not found: $harPath. Build it with packages/rnoh-keyboard-insets/harmony/build-har.ps1 first."
}
if (-not (Test-Path -LiteralPath $ohpmCachePath) -or -not (Test-Path -LiteralPath $packageLinkPath)) {
    throw 'Harmony OHPM modules are missing. Run pnpm --filter expo-harmony-example prebuild:harmony first.'
}

$ohpmCacheRoot = (Resolve-Path -LiteralPath $ohpmCachePath).Path.TrimEnd('\') + '\'
$packageLink = Get-Item -LiteralPath $packageLinkPath -Force
if ($packageLink.LinkType -ne 'Junction' -or -not $packageLink.Target) {
    throw "Expected the CNG OHPM package link to be a junction: $packageLinkPath"
}
$packageRoot = (Resolve-Path -LiteralPath $packageLink.Target).Path
if (-not $packageRoot.StartsWith($ohpmCacheRoot, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Refusing to refresh a package outside this Harmony project's OHPM cache: $packageRoot"
}

$archiveEntries = & tar -tzf $harPath
if ($LASTEXITCODE -ne 0 -or $archiveEntries -notcontains 'package/src/main/cpp/KeyboardInsetsViewComponentInstance.cpp') {
    throw "Workspace HAR is not a valid keyboard package archive: $harPath"
}

# OHPM keys its extracted package directory by dependency resolution, not by
# the changed bytes of a local HAR. Refresh this generated package before CMake
# autolinking reads it, otherwise Hvigor can silently reuse the previous C++.
Get-ChildItem -LiteralPath $packageRoot -Force | Remove-Item -Recurse -Force
& tar -xzf $harPath -C $packageRoot --strip-components=1
if ($LASTEXITCODE -ne 0) {
    throw "Failed to refresh the generated OHPM package from $harPath"
}

$cppSource = Get-Content -LiteralPath (Join-Path $packageRoot 'src/main/cpp/KeyboardInsetsViewComponentInstance.cpp') -Raw
$etsSource = Get-Content -LiteralPath (Join-Path $packageRoot 'src/main/ets/KeyboardInsetsPackage.ets') -Raw
if (-not $cppSource.Contains('ArkUI_NativeAnimateAPI_1') -or -not $cppSource.Contains('cppNativeStart')) {
    throw 'The refreshed OHPM package does not contain the native Animator implementation.'
}
if (-not $etsSource.Contains('nativeCurve')) {
    throw 'The refreshed OHPM package does not contain the keyboard animation metadata.'
}

$harHash = Get-Sha256 $harPath
Write-Output "Refreshed generated OHPM keyboard package from workspace HAR ($harHash)."
if ($RefreshOnly) {
    return
}

$sdkPath = $env:DEVECO_SDK_HOME
if (-not $sdkPath) {
    throw 'Set DEVECO_SDK_HOME to the DevEco SDK directory before building the HAP.'
}
$sdkPath = [IO.Path]::GetFullPath($sdkPath)
if (Test-Path -LiteralPath (Join-Path $sdkPath 'tools/hvigor/bin/hvigorw.bat')) {
    $devEcoRoot = $sdkPath
    $sdkPath = Join-Path $devEcoRoot 'sdk'
} else {
    $devEcoRoot = Split-Path $sdkPath -Parent
}
$env:DEVECO_SDK_HOME = $sdkPath
$hvigor = Join-Path $devEcoRoot 'tools/hvigor/bin/hvigorw.bat'
if (-not (Test-Path -LiteralPath $hvigor)) {
    throw "DevEco Hvigor was not found at $hvigor"
}

Push-Location $harmonyRoot
try {
    & $hvigor --mode module -p module=entry@default -p product=default -p buildMode=debug clean --no-daemon
    if ($LASTEXITCODE -ne 0) { throw "Hvigor clean failed with exit code $LASTEXITCODE" }

    & $hvigor --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon
    if ($LASTEXITCODE -ne 0) { throw "Hvigor assembleHap failed with exit code $LASTEXITCODE" }
} finally {
    Pop-Location
}

$hapPath = Join-Path $harmonyRoot 'entry/build/default/outputs/default/entry-default-unsigned.hap'
if (-not (Test-Path -LiteralPath $hapPath)) {
    throw "Hvigor reported success but did not produce $hapPath"
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($hapPath)
try {
    foreach ($abi in @('arm64-v8a', 'x86_64')) {
        $entry = $zip.GetEntry("libs/$abi/librnoh__keyboard_insets.so")
        if ($null -eq $entry) {
            throw "The HAP is missing the keyboard native library for $abi"
        }
        $source = $entry.Open()
        $buffer = [IO.MemoryStream]::new()
        try {
            $source.CopyTo($buffer)
            $nativeText = [Text.Encoding]::ASCII.GetString($buffer.ToArray())
            foreach ($marker in @('ArkUI_NativeAnimateAPI_1', 'cppNativeStart', 'cppNativeFinish')) {
                if (-not $nativeText.Contains($marker)) {
                    throw "The $abi keyboard library in the HAP is missing '$marker'"
                }
            }
            Write-Output "Verified native Animator markers in $abi keyboard library ($($entry.Length) bytes)."
        } finally {
            $source.Dispose()
            $buffer.Dispose()
        }
    }
} finally {
    $zip.Dispose()
}

$zip = [IO.Compression.ZipFile]::OpenRead($hapPath)
try {
    $etsEntry = $zip.GetEntry('ets/modules.abc')
    if ($null -eq $etsEntry) {
        throw 'The HAP is missing its ArkTS bytecode module.'
    }
    $etsStream = $etsEntry.Open()
    $etsBuffer = [IO.MemoryStream]::new()
    try {
        $etsStream.CopyTo($etsBuffer)
        $etsText = [Text.Encoding]::ASCII.GetString($etsBuffer.ToArray())
        foreach ($marker in @('nativeCurve', 'nativeDurationMs')) {
            if (-not $etsText.Contains($marker)) {
                throw "The ArkTS bytecode in the HAP is missing '$marker'"
            }
        }
        Write-Output 'Verified keyboard animation metadata in ets/modules.abc.'
    } finally {
        $etsStream.Dispose()
        $etsBuffer.Dispose()
    }
} finally {
    $zip.Dispose()
}

$hapHash = Get-Sha256 $hapPath
Write-Output "HAP: $hapPath"
Write-Output "HAP SHA-256: $hapHash"
