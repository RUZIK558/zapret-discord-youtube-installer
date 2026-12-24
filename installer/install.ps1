$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$ProgressPreference = 'SilentlyContinue'

$log = Join-Path $env:TEMP 'zapret-install.log'
function L([string]$msg) {
  $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $msg
  Write-Host $line
  Add-Content -LiteralPath $log -Value $line -Encoding UTF8
}
Set-Content -LiteralPath $log -Value ('=== Zapret installer ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ===') -Encoding UTF8

$installDir = 'C:\zapret'
$serviceName = 'zapret'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Assert-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $pr = New-Object Security.Principal.WindowsPrincipal($id)
  if (-not $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Требуются права администратора (UAC).'
  }
}

function Download-File([string]$Url, [string]$Out) {
  if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
    & curl.exe -sS -L -f --max-time 300 -o $Out $Url
    if ($LASTEXITCODE -ne 0) { throw "Ошибка скачивания: $Url" }
  } else {
    Invoke-WebRequest -Uri $Url -OutFile $Out -UseBasicParsing -TimeoutSec 300
  }
}

function Get-ReleaseAsset {
  L 'Запрашиваю последний релиз zapret-discord-youtube...'
  $json = & curl.exe -s -L --max-time 60 'https://api.github.com/repos/Flowseal/zapret-discord-youtube/releases/tags/2.0.0'
  if ($LASTEXITCODE -ne 0) { throw 'Не удалось получить данные релиза с GitHub.' }
  $rel = ($json | ConvertFrom-Json)
  $asset = $rel.assets | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
  if (-not $asset) { throw 'В релизе нет zip-ассета.' }
  L ("Релиз {0}, файл {1}, размер {2} байт" -f $rel.tag_name, $asset.name, $asset.size)

  $zip = Join-Path $env:TEMP 'zapret-release.zip'
  if (Test-Path $zip) { Remove-Item $zip -Force }
  Download-File $asset.browser_download_url $zip

  $actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
  $expected = ($asset.digest -replace '^sha256:', '').ToLower()
  if ($expected -ne 'd684dd566ff286a4c4fc5615e06455058859f01e98142e2853468a9509ac3d70' -or $actual -ne $expected) { throw "Контрольная сумма не совпала: $actual != $expected" }
  L 'SHA256 архива подтверждён.'
  Unblock-File $zip
  return $zip
}

function Remove-ZapretService {
  $svc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
  if ($svc) {
    L 'Останавливаю и удаляю прежнюю службу zapret...'
    try { Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue } catch {}
    & sc.exe delete $serviceName | Out-Null
    Start-Sleep -Seconds 2
  }
  Get-Process -Name 'winws2' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  $wd = Get-Service -Name 'WinDivert' -ErrorAction SilentlyContinue
  if ($wd) {
    L 'Останавливаю драйвер WinDivert...'
    try { Stop-Service -Name 'WinDivert' -Force -ErrorAction SilentlyContinue } catch {}
    & sc.exe delete 'WinDivert' | Out-Null
    Start-Sleep -Seconds 2
  }
}

function Install-Files([string]$ZipPath) {
  Remove-ZapretService

  $userBackup = Join-Path $env:TEMP 'zapret-user-lists'
  if (Test-Path $userBackup) { Remove-Item $userBackup -Recurse -Force }
  New-Item -ItemType Directory -Path $userBackup -Force | Out-Null
  $oldUserDir = Join-Path $installDir 'lists'
  if (Test-Path $oldUserDir) {
    Get-ChildItem -LiteralPath $oldUserDir -Filter '*-user.txt' -File -ErrorAction SilentlyContinue |
      Copy-Item -Destination $userBackup -Force
  }

  if (Test-Path $installDir) { Remove-Item -LiteralPath $installDir -Recurse -Force }
  $extract = Join-Path $env:TEMP 'zapret-extract'
  if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
  Expand-Archive -LiteralPath $ZipPath -DestinationPath $extract -Force
  $entries = @(Get-ChildItem -LiteralPath $extract -Force)
  if ($entries.Count -eq 1 -and $entries[0].PSIsContainer) {
    Move-Item -LiteralPath $entries[0].FullName -Destination $installDir
  } else {
    New-Item -ItemType Directory -Path $installDir -Force | Out-Null
    $entries | Move-Item -Destination $installDir -Force
  }

  Get-ChildItem -LiteralPath $userBackup -File -ErrorAction SilentlyContinue |
    Copy-Item -Destination (Join-Path $installDir 'lists') -Force

  if (-not (Test-Path (Join-Path $installDir 'service.bat')) -or
      -not (Test-Path (Join-Path $installDir 'bin\winws2.exe')) -or
      @(Get-ChildItem (Join-Path $installDir 'bin') -Filter '*.sys').Count -eq 0) {
    throw 'Распакованная сборка неполная (нет service.bat, winws2.exe или *.sys).'
  }
  if ($installDir -match '[\u0430-\u044F\u0410-\u042F\u0451\u0401]') {
    throw "Путь $installDir содержит кириллицу."
  }
  L ("Распаковано в {0}" -f $installDir)
}

function Apply-Scope {
  $lists = Join-Path $installDir 'lists'
  $discord = @(
    'dis.gd'
    'discord-attachments-uploads-prd.storage.googleapis.com'
    'discord.app'
    'discord.co'
    'discord.com'
    'discord.design'
    'discord.dev'
    'discord.gift'
    'discord.gifts'
    'discord.gg'
    'discord.media'
    'discord.new'
    'discord.store'
    'discord.status'
    'discord-activities.com'
    'discordactivities.com'
    'discordapp.com'
    'discordapp.net'
    'discordcdn.com'
    'discordmerch.com'
    'discordpartygames.com'
    'discordsays.com'
    'discordsez.com'
    'discordstatus.com'
  )
  $youtube = @(
    'yt3.ggpht.com'
    'yt4.ggpht.com'
    'yt3.googleusercontent.com'
    'googlevideo.com'
    'jnn-pa.googleapis.com'
    'stable.dl2.discordapp.net'
    'wide-youtube.l.google.com'
    'youtube-nocookie.com'
    'youtube-ui.l.google.com'
    'youtube.com'
    'youtubeembeddedplayer.googleapis.com'
    'youtubekids.com'
    'youtube.googleapis.com'
    'youtubei.googleapis.com'
    'youtu.be'
    'yt-video-upload.l.google.com'
    'ytimg.com'
    'ytimg.l.google.com'
  )
  [System.IO.File]::WriteAllText((Join-Path $lists 'list-general.txt'), (($discord -join "`n") + "`n"), $utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $lists 'list-google.txt'), (($youtube -join "`n") + "`n"), $utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $lists 'ipset-all.txt'), "203.0.113.113/32`n", $utf8NoBom)

  foreach ($flag in @('game_filter.enabled', 'check_updates.enabled')) {
    $p = Join-Path $installDir ('utils\' + $flag)
    if (Test-Path $p) { Remove-Item $p -Force }
  }
  $backup = Join-Path $lists 'ipset-all.txt.backup'
  if (Test-Path $backup) { Remove-Item $backup -Force }
  L ("Списки сужены: {0} discord-доменов, {1} youtube-доменов, IP-фильтр отключён" -f $discord.Count, $youtube.Count)
}

function Install-StrategyViaServiceBat([string]$StrategyName) {
  # Use the official service.bat menu logic (exact command line and registry escaping).
  $all = @(Get-ChildItem -LiteralPath $installDir -Filter '*.bat' -File |
    Where-Object { $_.Name -notlike 'service*' -and $_.Name -notlike '_*' } |
    Sort-Object { [Regex]::Replace($_.Name, '(\d+)', { $args[0].Value.PadLeft(8, '0') }) } |
    ForEach-Object { $_.Name })
  $idx = [array]::IndexOf([string[]]$all, $StrategyName) + 1
  if ($idx -lt 1) { return $false }

  $src = Get-Content -LiteralPath (Join-Path $installDir 'service.bat') -Raw
  $auto = $src
  $auto = $auto.Replace('set "menu_choice=null"', "set /a MENU_COUNT+=1`r`nif !MENU_COUNT! EQU 1 (set `"menu_choice=1`") else (set `"menu_choice=0`")")
  $auto = $auto.Replace("Where-Object { `$_.Name -notlike 'service*' }", "Where-Object { `$_.Name -notlike 'service*' -and `$_.Name -notlike '_*' }")
  $auto = $auto.Replace('set /p "menu_choice=   Select option (0-13): "', 'rem AUTO menu')
  $auto = $auto.Replace('set /p "choice=Select option (0-!count!, default: 0): "', ('set "choice={0}"' -f $idx))
  $auto = $auto.Replace('pause', 'rem AUTO pause')

  $autoBat = Join-Path $installDir '_auto.bat'
  $autoLog = Join-Path $installDir '_auto.log'
  $autoCmd = Join-Path $installDir '_run_auto.cmd'
  [System.IO.File]::WriteAllText($autoBat, $auto, $utf8NoBom)
  $runner = '@echo off' + "`r`n" + '"' + $autoBat + '" admin < NUL > "' + $autoLog + '" 2>&1' + "`r`n"
  [System.IO.File]::WriteAllText($autoCmd, $runner, $utf8NoBom)

  Start-Process -FilePath 'cmd.exe' -ArgumentList ('/c "' + $autoCmd + '"') -PassThru -Wait | Out-Null
  $ok = $false
  if (Test-Path $autoLog) {
    $content = Get-Content -LiteralPath $autoLog -Raw
    $ok = ($content -match 'CreateService SUCCESS') -or ($content -match 'StartService SUCCESS')
  }
  foreach ($f in @($autoBat, $autoCmd, $autoLog)) { if (Test-Path $f) { Remove-Item $f -Force -ErrorAction SilentlyContinue } }
  Start-Sleep -Seconds 5
  return $ok
}

function Test-Targets([int]$TimeoutSec = 12) {
  $proc = @(Get-Process -Name 'winws2' -ErrorAction SilentlyContinue)
  if ($proc.Count -eq 0) { return $false }
  $d = & curl.exe -4 -s -o NUL -w '%{http_code}' --max-time $TimeoutSec 'https://discord.com/app'
  $y = & curl.exe -4 -s -o NUL -w '%{http_code}' --max-time $TimeoutSec 'https://www.youtube.com'
  L ("Проверка: Discord={0}, YouTube={1}" -f $d, $y)
  return ($d -eq '200' -and $y -eq '200')
}

try {
  Assert-Admin
  L 'Права администратора подтверждены.'

  $zip = Get-ReleaseAsset
  Install-Files $zip
  Apply-Scope

  $priority = @(
    'general (FAKE TLS AUTO ALT2).bat'
    'general (FAKE TLS AUTO ALT4).bat'
    'general (FAKE TLS AUTO).bat'
    'general (ALT14).bat'
    'general (EXP).bat'
    'general.bat'
  )
  $all = @(Get-ChildItem -LiteralPath $installDir -Filter 'general*.bat' -File |
    Sort-Object { [Regex]::Replace($_.Name, '(\d+)', { $args[0].Value.PadLeft(8, '0') }) } |
    ForEach-Object { $_.Name })
  $ordered = @()
  foreach ($p in $priority) { if ($all -contains $p) { $ordered += $p } }
  foreach ($a in $all) { if ($ordered -notcontains $a) { $ordered += $a } }

  $winner = $null
  foreach ($name in $ordered) {
    L ("Пробую стратегию: {0}" -f $name)
    if (-not (Install-StrategyViaServiceBat $name)) { continue }
    if (Test-Targets) {
      $winner = $name
      L ("РАБОЧАЯ СТРАТЕГИЯ: {0}" -f $name)
      break
    }
  }

  if (-not $winner) {
    L 'ВНИМАНИЕ: ни одна стратегия не открыла Discord и YouTube одновременно.'
    L 'Запустите C:\zapret\service.bat -> Install Service и попробуйте другие стратегии вручную.'
  } else {
    [System.IO.File]::WriteAllText((Join-Path $installDir '_chosen_strategy.txt'), ($winner -replace '\.bat$', ''), $utf8NoBom)
  }

  L '=== Итог ==='
  L ('Служба: ' + ((sc.exe query $serviceName | Select-String 'STATE').Line.Trim()))
  L ('Автозапуск (Start): ' + (Get-ItemProperty ('HKLM:\System\CurrentControlSet\Services\' + $serviceName) -Name Start).Start)
  $wdLine = sc.exe query WinDivert | Select-String 'STATE'
  if ($wdLine) { L ('WinDivert: ' + $wdLine.Line.Trim()) } else { L 'WinDivert: не запущен' }
  L ('Discord: ' + (& curl.exe -4 -s -o NUL -w '%{http_code}' --max-time 15 'https://discord.com/app'))
  L ('YouTube: ' + (& curl.exe -4 -s -o NUL -w '%{http_code}' --max-time 15 'https://www.youtube.com'))
  L ('Лог: ' + $log)

  if (-not $winner) { exit 1 }
  L 'ГОТОВО: Discord и YouTube работают через Zapret, остальные сайты не затрагиваются.'
} catch {
  L ('ОШИБКА: ' + $_.Exception.Message)
  exit 1
}
