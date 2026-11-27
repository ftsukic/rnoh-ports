param(
    [string]$DevEco = $env:DEVECO_SDK_HOME,
    [string]$CompatibleSdkVersion = '5.0.0(12)',
    [string]$Stage = (Join-Path ([IO.Path]::GetTempPath()) ("rnoh-keyboard-har-" + [guid]::NewGuid().ToString("N").Substring(0, 8)))
)

$ErrorActionPreference = 'Stop'
if (-not $DevEco) { throw 'Set DEVECO_SDK_HOME or pass -DevEco.' }
if (-not (Test-Path (Join-Path $DevEco 'tools/hvigor/bin/hvigorw.bat'))) {
    $DevEco = Split-Path $DevEco -Parent
}
$hvigor = Join-Path $DevEco 'tools/hvigor/bin/hvigorw.bat'
$ohpm = Join-Path $DevEco 'tools/ohpm/bin/ohpm.bat'
$env:DEVECO_SDK_HOME = Join-Path $DevEco 'sdk'
if (-not ((Test-Path $hvigor) -and (Test-Path $ohpm))) {
    throw 'DevEco Studio Hvigor and ohpm are required. Pass -DevEco with the installation path.'
}

$repo = Resolve-Path (Join-Path $PSScriptRoot '../../..')
$rnoh = Resolve-Path (Join-Path $repo 'apps/expo-harmony/node_modules/@react-native-oh/react-native-harmony/react_native_openharmony.har')
$stageRoot = [IO.Path]::GetFullPath($Stage)
$module = Join-Path $stageRoot 'keyboard_insets'
New-Item -Force -ItemType Directory -Path $module, (Join-Path $stageRoot 'hvigor'), (Join-Path $stageRoot 'AppScope') | Out-Null
foreach ($inputName in @('src', 'Index.ets', 'hvigorfile.ts', 'oh-package.json5', 'build-profile.json5')) {
    Copy-Item (Join-Path "$PSScriptRoot/keyboard_insets" $inputName) $module -Recurse -Force
}
'{"app":{"bundleName":"com.ftsukic.rnohkeyboardharbuild","vendor":"rnoh-ports","versionCode":1,"versionName":"1.0.0"}}' |
    Set-Content -Encoding utf8 (Join-Path $stageRoot 'AppScope/app.json5')
Copy-Item $rnoh (Join-Path $stageRoot 'rnoh.har') -Force

'{"modelVersion":"6.0.0","name":"keyboard-insets-build","version":"1.0.0","dependencies":{"@rnoh/react-native-openharmony":"file:./rnoh.har"},"overrides":{"@rnoh/react-native-openharmony":"file:./rnoh.har"}}' |
    Set-Content -Encoding utf8 (Join-Path $stageRoot 'oh-package.json5')
'{"modelVersion":"6.0.0","dependencies":{},"execution":{"typeCheck":true}}' |
    Set-Content -Encoding utf8 (Join-Path $stageRoot 'hvigor/hvigor-config.json5')
"import { appTasks } from '@ohos/hvigor-ohos-plugin'; export default { system: appTasks, plugins: [] };" |
    Set-Content -Encoding utf8 (Join-Path $stageRoot 'hvigorfile.ts')
"{`"app`":{`"products`":[{`"name`":`"default`",`"compatibleSdkVersion`":`"$CompatibleSdkVersion`",`"targetSdkVersion`":`"26.0.0`",`"runtimeOS`":`"HarmonyOS`"}],`"buildModeSet`":[{`"name`":`"release`"}]},`"modules`":[{`"name`":`"keyboard_insets`",`"srcPath`":`"./keyboard_insets`",`"targets`":[{`"name`":`"default`",`"applyToProducts`":[`"default`"]}]}]}" |
    Set-Content -Encoding utf8 (Join-Path $stageRoot 'build-profile.json5')

Push-Location $stageRoot
try {
    & $ohpm install --all
    if ($LASTEXITCODE -ne 0) { throw "ohpm failed in $stageRoot" }
    & $hvigor --mode module -p module=keyboard_insets@default -p product=default -p buildMode=release assembleHar --no-daemon
    if ($LASTEXITCODE -ne 0) { throw "assembleHar failed in $stageRoot" }
    $har = @(Get-ChildItem (Join-Path $module 'build/default/outputs') -Recurse -Filter '*.har')
    if ($har.Count -ne 1) { throw "Expected one built HAR in $module/build." }
    Copy-Item $har[0].FullName (Join-Path $PSScriptRoot 'keyboard_insets.har') -Force
    Get-FileHash (Join-Path $PSScriptRoot 'keyboard_insets.har')
}
finally {
    Pop-Location
}
