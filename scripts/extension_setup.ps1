# One-time setup on the home PC: a light clone holding only extension/ (seconds to update,
# instead of pulling every report file), plus a scheduled task that keeps it current.
# The extension notices the new version on disk within ~5 minutes and reloads itself.
#
#   powershell -ExecutionPolicy Bypass -File scripts\extension_setup.ps1
#
# Re-running is safe (updates the task). To remove: Unregister-ScheduledTask "MASLULIM extension update"
param(
  [string]$Dir = (Join-Path $env:LOCALAPPDATA "MASLULIM-extension"),
  [int]$Minutes = 60
)
$ErrorActionPreference = "Stop"
$Repo = "https://github.com/Revach123/MASLULIM.git"
$TaskName = "MASLULIM extension update"

if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw "git was not found in PATH" }

if (-not (Test-Path (Join-Path $Dir ".git"))) {
  if ((Test-Path $Dir) -and (Get-ChildItem $Dir -Force | Select-Object -First 1)) {
    throw "$Dir exists and is not a git clone - choose another folder with -Dir"
  }
  git clone --depth 1 --filter=blob:none --sparse $Repo $Dir
  if ($LASTEXITCODE) { throw "git clone failed" }
}
git -C $Dir sparse-checkout set extension
if ($LASTEXITCODE) { throw "git sparse-checkout failed" }

# The folder is managed only by this task, so a hard reset to origin/main is safe and never
# gets stuck on a merge. Credential prompts are disabled: a hidden task cannot answer them.
$q = $Dir.Replace("'", "''")
$cmd = "`$env:GIT_TERMINAL_PROMPT='0'; " +
       "git -C '$q' -c credential.interactive=never fetch --depth 1 -q origin main; " +
       "if (`$LASTEXITCODE -eq 0) { git -C '$q' reset --hard -q FETCH_HEAD }; exit `$LASTEXITCODE"
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
  -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -Command `"$cmd`""

$user = "$env:USERDOMAIN\$env:USERNAME"
$atLogon = New-ScheduledTaskTrigger -AtLogOn -User $user
$repeat = New-ScheduledTaskTrigger -Daily -At "00:00"
$repeat.Repetition = (New-ScheduledTaskTrigger -Once -At "00:00" `
  -RepetitionInterval (New-TimeSpan -Minutes $Minutes) -RepetitionDuration (New-TimeSpan -Days 1)).Repetition
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries `
  -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
$principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger @($atLogon, $repeat) `
  -Settings $settings -Principal $principal -Force | Out-Null
Start-ScheduledTask -TaskName $TaskName

$ext = Join-Path $Dir "extension"
Write-Host ""
Write-Host "Done. Extension folder (kept up to date every $Minutes minutes and at logon):"
Write-Host "  $ext"
Write-Host ""
Write-Host "One-time steps in chrome://extensions:"
Write-Host "  1. Remove the old copy of the extension (the one loaded from Documents\GitHub\MASLULIM)."
Write-Host "  2. 'Load unpacked' -> choose the folder above."
Write-Host "  3. Open the extension options and paste the GitHub token again (owner/repo are filled in)."
