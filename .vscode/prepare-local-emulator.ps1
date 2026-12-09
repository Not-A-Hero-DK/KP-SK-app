param([switch]$StartEmulator)

$ErrorActionPreference = 'Stop'
$avd = 'KP_Debug_API_36'
$sdk = @($env:ANDROID_SDK_ROOT, $env:ANDROID_HOME, (Join-Path $env:LOCALAPPDATA 'Android\sdk')) |
  Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'platform-tools\adb.exe')) } |
  Select-Object -First 1
if (-not $sdk) { throw 'Android SDK not found. Set ANDROID_HOME or install Android Platform-Tools.' }
$adb = Join-Path $sdk 'platform-tools\adb.exe'

function Find-Emulator {
  $devices = @(& $adb devices | ForEach-Object {
    if ($_ -match '^(emulator-\d+)\s+device\s*$') { $Matches[1] }
  })
  if ($LASTEXITCODE -ne 0) { throw 'adb devices failed.' }
  foreach ($id in $devices) {
    $avdName = @(& $adb -s $id emu avd name 2>$null)
    if ($LASTEXITCODE -eq 0 -and $avdName -contains $avd) { return $id }
  }
  if (-not $StartEmulator -and $devices.Count -eq 1) { return $devices[0] }
}

$device = Find-Emulator
if (-not $device -and $StartEmulator) {
  $emulator = Join-Path $sdk 'emulator\emulator.exe'
  if (-not (Test-Path -LiteralPath $emulator)) { throw 'Install Android Emulator in the Android SDK.' }
  if (@(& $emulator -list-avds) -notcontains $avd) {
    throw "Create an Android Virtual Device named $avd, or start an emulator manually and use the local run profile."
  }
  Start-Process -FilePath $emulator -ArgumentList @('-avd', $avd) -WindowStyle Hidden
  $deadline = (Get-Date).AddMinutes(2)
  do {
    Start-Sleep -Seconds 2
    $device = Find-Emulator
  } until ($device -or (Get-Date) -ge $deadline)
}
if (-not $device) { throw 'Start the KP debug emulator or leave only one Android emulator running.' }

foreach ($port in @(8000, 8081)) {
  & $adb -s $device reverse "tcp:$port" "tcp:$port"
  if ($LASTEXITCODE -ne 0) { throw "Cannot forward port $port on $device." }
}
Write-Host "My KP and book-preview ports forwarded on $device."
