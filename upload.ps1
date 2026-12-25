$ErrorActionPreference = 'Stop'
$site = Join-Path $PSScriptRoot 'site'
$settingsFile = Join-Path $PSScriptRoot 'upload-settings.txt'

if (-not (Test-Path (Join-Path $site 'index.html'))) {
    Write-Host 'The site folder is missing. Extract the whole zip first, then run upload.bat again.' -ForegroundColor Red
    exit 1
}

$settings = @{ host = 'ftpupload.net'; user = ''; folder = 'htdocs' }
if (Test-Path $settingsFile) {
    foreach ($line in Get-Content $settingsFile) {
        $name, $value = $line -split '=', 2
        if ($value) { $settings[$name.Trim()] = $value.Trim() }
    }
}

function Ask($question, $current) {
    $shown = if ($current) { "$question [$current]" } else { $question }
    $answer = Read-Host $shown
    if ($answer) { $answer.Trim() } else { $current }
}

Write-Host 'Press Enter to keep the answer in brackets.'
$settings.host = Ask 'FTP server' $settings.host
$settings.user = Ask 'FTP username (starts with if0_ on InfinityFree)' $settings.user
$settings.folder = (Ask 'Folder on the server' $settings.folder).Trim('/')
if (-not $settings.user) { Write-Host 'The FTP username is needed.' -ForegroundColor Red; exit 1 }
"host=$($settings.host)", "user=$($settings.user)", "folder=$($settings.folder)" | Set-Content $settingsFile

$secret = Read-Host 'FTP password' -AsSecureString
$password = (New-Object System.Net.NetworkCredential('', $secret)).Password

function Quote($text) { '"' + $text.Replace('\', '\\').Replace('"', '\"') + '"' }

$base = "ftp://$($settings.host)/"
if ($settings.folder) { $base += $settings.folder + '/' }

$old = 'assets/img/nunsa-home.webp', 'assets/img/nunsa-gallery.webp', 'assets/img/nunsa-checkin.webp',
    'assets/img/kav.webp', 'assets/img/kav-small.webp', 'assets/img/logo.webp', 'assets/fonts/bigshoulders.woff2'

$files = Get-ChildItem $site -Recurse -File -Force | Where-Object {
    $path = $_.FullName.Substring($site.Length + 1).Replace('\', '/')
    $path -notin 'config.php', '.gitignore' -and $path -notin $old -and ($path -notlike 'storage/*' -or $path -eq 'storage/.htaccess')
}

$waiting = @($files | ForEach-Object {
    [pscustomobject]@{ File = $_.FullName.Replace('\', '/'); Path = $_.FullName.Substring($site.Length + 1).Replace('\', '/') }
} | Sort-Object { $_.Path -eq 'index.html' }, { $_.Path -eq '.htaccess' }, Path)

$root = if ($settings.folder) { $settings.folder + '/' } else { '' }
$curl = if ($env:OS -eq 'Windows_NT') { 'curl.exe' } else { 'curl' }
$total = $waiting.Count
$rounds = 10

function Send($batch, $round) {
    $list = @(
        'ssl-reqd'
        'ftp-create-dirs'
        'silent'
        'connect-timeout = 30'
        'speed-limit = 1'
        'speed-time = 40'
        'user = ' + (Quote "$($settings.user):$password")
        'write-out = "%{exitcode} %{url_effective}\n"'
    )
    if ($round % 2) { $list += 'tls-max = 1.2' }
    if ($env:OS -eq 'Windows_NT') { $list += 'ssl-revoke-best-effort' }
    if ($env:UPLOAD_TEST_CA) { $list += 'cacert = ' + (Quote $env:UPLOAD_TEST_CA) }
    if (-not $batch) {
        $list += 'list-only'
        $list += 'output = ' + (Quote ([System.IO.Path]::GetTempPath().Replace('\', '/') + 'addison-login-check.txt'))
        $list += 'url = ' + (Quote $base)
        foreach ($name in $old) { $list += 'quote = ' + (Quote "*DELE $root$name") }
    }
    foreach ($item in $batch) {
        $list += 'upload-file = ' + (Quote $item.File)
        $list += 'url = ' + (Quote ($base + $item.Path))
    }

    $temp = [System.IO.Path]::GetTempFileName()
    try {
        [System.IO.File]::WriteAllLines($temp, [string[]]$list)
        & $curl --config $temp
    }
    finally {
        Remove-Item $temp -Force
    }
}

function Stop-WithMessage($text) {
    Write-Host $text -ForegroundColor Red
    exit 1
}

Write-Host 'Signing in...'
$code = [int]("$(Send @() 1)" -split ' ')[0]
switch ($code) {
    0 { }
    6 { Stop-WithMessage 'The server was not found. Check your internet and the FTP server name.' }
    9 { Stop-WithMessage 'That folder does not exist on the server. Check it in File Manager.' }
    60 { Stop-WithMessage 'The server could not prove who it is, so nothing was sent. Try another network.' }
    64 { Stop-WithMessage 'The server refused a secure connection, so nothing was sent.' }
    67 { Stop-WithMessage 'Wrong FTP username or password.' }
    default { Stop-WithMessage "Could not sign in (curl error $code). Check your internet and run upload.bat again." }
}

Write-Host "Uploading $total files. Keep this window open."

for ($round = 1; $round -le $rounds -and $waiting; $round++) {
    # index.html waits until everything it needs is on the server
    $batch = @($waiting | Where-Object { $_.Path -ne 'index.html' })
    if (-not $batch) { $batch = $waiting }
    $sent = @()
    $lastCode = 0

    Send $batch $round | ForEach-Object {
        $code, $url = "$_" -split ' ', 2
        $path = "$url".Substring([Math]::Min($base.Length, "$url".Length))
        if ($code -eq '0') {
            $sent += $path
            Write-Host "  sent $path"
        }
        else {
            $lastCode = [int]$code
        }
    }

    $waiting = @($waiting | Where-Object { $_.Path -notin $sent })
    if ($lastCode -and $round -lt $rounds) {
        Write-Host "  $($waiting.Count) left, trying them again..." -ForegroundColor Yellow
        Start-Sleep -Seconds 4
    }
}

if ($waiting) {
    $waiting | ForEach-Object { Write-Host "  not sent: $($_.Path)" -ForegroundColor Red }
    Stop-WithMessage "The server keeps refusing these files (last error $lastCode). Wait ten minutes, then run upload.bat again."
}

Write-Host "Done. $total files uploaded." -ForegroundColor Green
