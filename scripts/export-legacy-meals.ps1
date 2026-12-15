param(
    [string]$AdbPath = 'adb.exe',
    [string]$Serial,
    [string]$OutputPath = 'NutriSnap-meals.json'
)

$ErrorActionPreference = 'Stop'
$output = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
if (Test-Path -LiteralPath $output) {
    throw 'The backup file already exists. Choose a new path with -OutputPath.'
}

if ($Serial -and $Serial -notmatch '^[a-zA-Z0-9._:-]+$') { throw 'Invalid ADB serial.' }
$target = if ($Serial) { "-s $Serial " } else { '' }
$options = New-Object System.Diagnostics.ProcessStartInfo
$options.FileName = (Get-Command $AdbPath -CommandType Application).Source
$options.Arguments = "${target}exec-out run-as com.nutrisnap.nutrisnap cat shared_prefs/FlutterSharedPreferences.xml"
$options.UseShellExecute = $false
$options.CreateNoWindow = $true
$options.RedirectStandardOutput = $true
$options.StandardOutputEncoding = [Text.Encoding]::UTF8
$process = [Diagnostics.Process]::Start($options)
try {
    $raw = $process.StandardOutput.ReadToEnd()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw 'Could not read the installed debug APK. Check adb devices and keep the old app installed.' }
} finally {
    $process.Dispose()
}
$preferences = New-Object System.Xml.XmlDocument
$preferences.XmlResolver = $null
$preferences.LoadXml($raw)
$log = $preferences.SelectSingleNode('/map/string[@name="flutter.log"]')
if (!$log) { throw 'No meal history was found in the old APK.' }
$stream = [IO.File]::Open($output, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
try {
    $bytes = [Text.Encoding]::UTF8.GetBytes($log.InnerText)
    $stream.Write($bytes, 0, $bytes.Length)
} finally {
    $stream.Dispose()
}
Write-Output "Meal backup saved to $output"
