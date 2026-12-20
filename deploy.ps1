#requires -Version 5.1
<#
Minimal Xiaozhi baseline deployment helper for Zhiban 1X (GS705B).
ASCII-only on purpose so Windows PowerShell 5.1 can parse it under any code page.

Modes:
  Preflight : read-only identity / baseline / space / Wi-Fi / power evidence
  Backup    : Preflight + pull original files + tar of /var/upgrade
  Deploy    : Preflight + push/verify/rename the six package files (requires Backup)
  Verify    : wait >=150s uptime, then read-only post-deploy checks

This script never touches launcher/manager/rootfs/NAND raw partitions and never installs
campus-network, music-player, agent or DSH/secondary-screen components.
#>
[CmdletBinding()]
param(
    [ValidateSet('Preflight','Backup','Deploy','Verify')]
    [string]$Mode = 'Preflight',
    [string]$Adb = '',
    [string]$Serial = '',
    [string]$PackageDir = '',
    [Parameter(Mandatory=$true)]
    [string]$EvidenceDir,
    [switch]$Reboot,
    [switch]$AllowOverwrite
)

$ErrorActionPreference = 'Stop'
if (-not $PackageDir) { $PackageDir = $PSScriptRoot }
if (-not $Adb) { $Adb = Join-Path $env:USERPROFILE 'AppData\Local\Android\Sdk\platform-tools\adb.exe' }
if (-not (Test-Path -LiteralPath $Adb)) { throw "adb not found: $Adb" }
if (-not (Test-Path -LiteralPath $PackageDir)) { throw "PackageDir not found: $PackageDir" }
if (-not (Test-Path -LiteralPath $EvidenceDir)) { New-Item -ItemType Directory -Path $EvidenceDir -Force | Out-Null }
$EvidenceDir = (Resolve-Path -LiteralPath $EvidenceDir).Path
$script:DeviceSerial = $Serial
$script:Transcript = New-Object System.Collections.Generic.List[string]

function Log {
    param([string]$Message)
    Write-Host $Message
    $script:Transcript.Add($Message) | Out-Null
}

function Save-Text {
    param([string]$Path, [string]$Text)
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function Invoke-Adb {
    param([string[]]$AdbArgs, [switch]$AllowFail)
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $raw = & $Adb @AdbArgs 2>&1
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    $lines = @()
    foreach ($item in $raw) { $lines += $item.ToString() }
    $text = ($lines -join "`n")
    if ($code -ne 0 -and -not $AllowFail) {
        throw ("adb failed (exit {0}): {1}`n{2}" -f $code, ($AdbArgs -join ' '), $text)
    }
    return [pscustomobject]@{ Code = $code; Text = $text }
}

function Resolve-Device {
    $r = Invoke-Adb -AdbArgs @('start-server') -AllowFail
    $r = Invoke-Adb -AdbArgs @('devices','-l') -AllowFail
    Log ("adb devices -l:`n" + $r.Text)
    $ready = @()
    $bad = @()
    foreach ($line in ($r.Text -split "`r?`n")) {
        if ($line -match '^(\S+)\s+device(\s|$)') { $ready += $Matches[1] }
        elseif ($line -match '^(\S+)\s+(unauthorized|offline|no permissions)') { $bad += $Matches[0] }
    }
    if ($Serial) {
        if ($ready -notcontains $Serial) { throw "Requested serial '$Serial' is not an authorized online ADB device. Seen: $($ready -join ','); bad: $($bad -join ';')" }
        $script:DeviceSerial = $Serial
    } elseif ($ready.Count -eq 1) {
        $script:DeviceSerial = $ready[0]
    } elseif ($ready.Count -eq 0) {
        throw "No authorized online ADB device. Check USB data cable/port, robot power and adb devices -l. Bad entries: $($bad -join ';')"
    } else {
        throw "Multiple ADB devices found ($($ready -join ', ')); pass -Serial explicitly."
    }
    Log ("Selected ADB serial: " + $script:DeviceSerial)
}

function Invoke-Sh {
    param([string]$Command, [switch]$AllowFail)
    $a = @('-s', $script:DeviceSerial, 'shell', $Command)
    return Invoke-Adb -AdbArgs $a -AllowFail:$AllowFail
}

function Get-LocalHash {
    param([string]$Path, [string]$Algorithm)
    return (Get-FileHash -LiteralPath $Path -Algorithm $Algorithm).Hash.ToLowerInvariant()
}

function Get-DeviceMd5 {
    param([string]$Md5Text, [string]$RemotePath)
    foreach ($line in ($Md5Text -split "`r?`n")) {
        if ($line -match '^([0-9a-fA-F]{32})\s+(.+)$') {
            $p = $Matches[2].Trim()
            if ($p -eq $RemotePath -or $p.EndsWith($RemotePath)) { return $Matches[1].ToLowerInvariant() }
        }
    }
    return $null
}

function Get-FreeKb {
    param([string]$DfText)
    $lines = @($DfText -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 })
    if ($lines.Count -lt 2) { return $null }
    $f = @($lines[1].Trim() -split '\s+')
    if ($f.Count -lt 4) { return $null }
    $v = 0
    if ([int]::TryParse($f[3], [ref]$v)) { return $v }
    return $null
}

function Test-WifiReady {
    param([string]$StateText, [string]$CarrierText, [string]$IfconfigText)
    $hasIp = ($IfconfigText -match 'inet addr:\d+\.\d+\.\d+\.\d+' -or $IfconfigText -match 'inet \d+\.\d+\.\d+\.\d+')
    $state = $StateText.Trim()
    $carrier = $CarrierText.Trim()
    return ($hasIp -and ($state -eq 'up' -or $state -eq 'unknown') -and ($carrier -eq '1' -or $carrier -eq ''))
}

function Invoke-Preflight {
    param([switch]$Quiet)
    Resolve-Device
    $id = Invoke-Sh -Command 'id'
    if ($id.Text -notmatch 'uid=0\(root\)') { throw "ADB shell is not root: $($id.Text)" }

    $cmds = [ordered]@{
        id = 'id'
        uname = 'uname -a; cat /proc/version'
        model = 'cat /proc/device-tree/model 2>/dev/null; cat /sys/firmware/devicetree/base/model 2>/dev/null; echo'
        uptime = 'cat /proc/uptime'
        df = 'df -k /var/upgrade /tmp / /mnt/udisk 2>/dev/null'
        mounts = 'mount'
        var_upgrade_ls = 'ls -la /var/upgrade 2>/dev/null'
        var_upgrade_tree = 'ls -laR /var/upgrade 2>/dev/null'
        var_upgrade_md5 = 'cd /var/upgrade 2>/dev/null && find . -type f | sort | xargs md5sum 2>/dev/null'
        key_md5 = 'md5sum /usr/bin/sair /usr/lib/libsair_asr.so /usr/local/resource/duilite/saveprofile.txt /etc/init.d/rcS /etc/test.sh /etc/init.d/test.sh /etc/user/def_config.bin /usr/bin/manager /usr/bin/launcher 2>/dev/null'
        ps = 'ps w'
        sair_state = 'cat /tmp/sair_state.json 2>/dev/null'
        wlan = 'ifconfig wlan0 2>/dev/null; echo ---operstate---; cat /sys/class/net/wlan0/operstate 2>/dev/null; echo ---carrier---; cat /sys/class/net/wlan0/carrier 2>/dev/null; echo'
        battery = 'for f in /sys/class/power_supply/battery/capacity /sys/class/power_supply/battery/status /sys/class/power_supply/battery/voltage_now /sys/class/power_supply/battery/current_now /sys/class/power_supply/atc260x-usb/online /sys/class/power_supply/atc260x-wall/online; do echo "$f=$(cat $f 2>/dev/null)"; done'
        usb = 'cat /sys/class/android_usb/android0/state 2>/dev/null; cat /sys/class/android_usb/android0/functions 2>/dev/null'
        proc_tcp = 'cat /proc/net/tcp 2>/dev/null'
    }

    $res = @{}
    foreach ($k in $cmds.Keys) {
        $r = Invoke-Sh -Command $cmds[$k] -AllowFail
        $res[$k] = $r.Text
        Save-Text -Path (Join-Path $EvidenceDir ("preflight_{0}.txt" -f $k)) -Text $r.Text
    }
    if (-not $Quiet) { Log ("id: " + $res['id'].Trim()) }
    Log ("model: " + (($res['model'] -replace "`0",' ').Trim()))
    Log ("df:`n" + $res['df'])

    if ($res['model'] -notmatch 'ats3605|GS705B|gs705b') {
        Log "WARN: device-tree model did not explicitly contain ats3605/GS705B; inspect evidence before writing."
    }

    $sairMd5 = Get-DeviceMd5 -Md5Text $res['key_md5'] -RemotePath '/usr/bin/sair'
    $libMd5 = Get-DeviceMd5 -Md5Text $res['key_md5'] -RemotePath '/usr/lib/libsair_asr.so'
    $rcsMd5 = Get-DeviceMd5 -Md5Text $res['key_md5'] -RemotePath '/etc/init.d/rcS'
    $testHookMd5 = Get-DeviceMd5 -Md5Text $res['key_md5'] -RemotePath '/etc/test.sh'
    if (-not $testHookMd5) { $testHookMd5 = Get-DeviceMd5 -Md5Text $res['key_md5'] -RemotePath '/etc/init.d/test.sh' }
    Log ("original /usr/bin/sair md5: " + $sairMd5)
    Log ("original /usr/lib/libsair_asr.so md5: " + $libMd5)
    Log ("original /etc/init.d/rcS md5: " + $rcsMd5)
    Log ("original /etc/test.sh (or /etc/init.d/test.sh) md5: " + $testHookMd5)
    if ($sairMd5 -ne '740576487f9306a1dc6aa3cdbc1a15e1') { throw "Unexpected original /usr/bin/sair md5 ($sairMd5); expected factory 740576487f9306a1dc6aa3cdbc1a15e1. Stop and inspect." }
    if ($libMd5 -ne '3543714fd4a607be1e9e4db29830859e') { throw "Unexpected /usr/lib/libsair_asr.so md5 ($libMd5); expected 3543714fd4a607be1e9e4db29830859e. Stop and inspect." }
    if ($rcsMd5 -and $rcsMd5 -ne 'f08930ac2106d2339d7cf468317a04bc') { throw "Unexpected /etc/init.d/rcS md5 ($rcsMd5); expected factory f08930ac2106d2339d7cf468317a04bc. Stop and inspect." }
    if ($testHookMd5 -and $testHookMd5 -ne 'c48467893dbc9e39ecc5268c75e1f702') { throw "Unexpected /etc/test.sh hook md5 ($testHookMd5); expected factory c48467893dbc9e39ecc5268c75e1f702. Stop and inspect." }

    $freeKb = Get-FreeKb -DfText $res['df']
    Log ("/var/upgrade free KB: " + $freeKb)
    if ($null -eq $freeKb -or $freeKb -lt 2048) { throw "Insufficient/unknown free space on /var/upgrade (need >=2048 KB)." }

    $targets = @('sair','xwebd','test.sh','boot_watchdog.sh','use_limit_exhausted.mp3','xwebd_persist.conf')
    $present = @()
    foreach ($t in $targets) {
        $chk = Invoke-Sh -Command ("[ -e /var/upgrade/{0} ] && echo YES || echo NO" -f $t) -AllowFail
        if ($chk.Text.Trim() -eq 'YES') { $present += $t }
    }
    Log ("pre-existing target files: " + ($(if ($present.Count) { $present -join ', ' } else { '(none)' })))
    if ($present.Count -and -not $AllowOverwrite) {
        throw ("Target files already exist in /var/upgrade: {0}. This is not a clean factory baseline; inspect and rerun with -AllowOverwrite only after verified backup." -f ($present -join ', '))
    }

    $ifText = $res['wlan']
    $ifconfigPart = $ifText
    if ($ifText -match '(?s)^(.*?)---operstate---\r?\n?([^\r\n]*)\r?\n?---carrier---\r?\n?([^\r\n]*)') {
        $ifconfigPart = $Matches[1]
        $oper = $Matches[2].Trim()
        $car = $Matches[3].Trim()
    } else { $oper = ''; $car = '' }
    $wifiOk = Test-WifiReady -StateText $oper -CarrierText $car -IfconfigText $ifconfigPart
    Log ("Wi-Fi ready (wlan0 has IP, carrier/up): " + $wifiOk)
    Save-Text -Path (Join-Path $EvidenceDir 'preflight_summary.txt') -Text ("serial=$($script:DeviceSerial)`noriginal_sair_md5=$sairMd5`noriginal_libsair_asr_md5=$libMd5`noriginal_rcS_md5=$rcsMd5`noriginal_test_hook_md5=$testHookMd5`nfree_kb=$freeKb`npreexisting_targets=$($present -join ',')`nwifi_ready=$wifiOk`n")
    return [pscustomobject]@{ Pre = $res; WifiReady = $wifiOk; FreeKb = $freeKb; Existing = $present }
}

function Assert-PackageIntegrity {
    $sumFile = Join-Path $PackageDir 'SHA256SUMS.txt'
    if (-not (Test-Path -LiteralPath $sumFile)) { throw "Missing $sumFile" }
    $seen = @{}
    foreach ($line in (Get-Content -LiteralPath $sumFile)) {
        if ($line -match '^([0-9a-f]{64})\s+(.+)$') {
            $exp = $Matches[1]; $name = $Matches[2].Trim()
            $fp = Join-Path $PackageDir $name
            if (-not (Test-Path -LiteralPath $fp)) { throw "Package file missing: $name" }
            $act = Get-LocalHash -Path $fp -Algorithm SHA256
            if ($act -ne $exp) { throw "Local package SHA256 mismatch: $name exp=$exp act=$act" }
            $seen[$name] = $act
        }
    }
    foreach ($req in @('sair','xwebd','test.sh','boot_watchdog.sh','use_limit_exhausted.mp3','xwebd_persist.conf')) {
        if (-not $seen.ContainsKey($req)) { throw "SHA256SUMS.txt is missing $req" }
    }
    Log "Local package SHA256SUMS verified."
}

function Invoke-Backup {
    $pf = Invoke-Preflight
    $backupDir = Join-Path $EvidenceDir 'backup'
    if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }

    $pulls = @(
        @{ Remote='/usr/bin/sair'; Local='usr_bin_sair'; Expected='740576487f9306a1dc6aa3cdbc1a15e1' },
        @{ Remote='/usr/lib/libsair_asr.so'; Local='usr_lib_libsair_asr.so'; Expected='3543714fd4a607be1e9e4db29830859e' },
        @{ Remote='/usr/local/resource/duilite/saveprofile.txt'; Local='saveprofile.txt'; Expected='ce17e9cc7ecd2cd72696f179e557d492' },
        @{ Remote='/etc/init.d/rcS'; Local='etc_init.d_rcS'; Expected='f08930ac2106d2339d7cf468317a04bc' },
        @{ Remote='/etc/test.sh'; Local='etc_test.sh'; Expected='c48467893dbc9e39ecc5268c75e1f702'; Optional=$true },
        @{ Remote='/etc/init.d/test.sh'; Local='etc_init.d_test.sh'; Expected='c48467893dbc9e39ecc5268c75e1f702'; Optional=$true },
        @{ Remote='/etc/user/def_config.bin'; Local='etc_user_def_config.bin'; Expected='97cb5d7e9a71e13108cd19328ff47658' },
        @{ Remote='/usr/bin/manager'; Local='usr_bin_manager'; Expected='42bdaf8635b7153de34356fb518ad30d' },
        @{ Remote='/usr/bin/launcher'; Local='usr_bin_launcher'; Expected='53896a492dba21bf0e6471239eb78777' }
    )
    $hashLines = @()
    foreach ($p in $pulls) {
        $local = Join-Path $backupDir $p.Local
        if (Test-Path -LiteralPath $local) { Remove-Item -LiteralPath $local -Force }
        $r = Invoke-Adb -AdbArgs @('-s', $script:DeviceSerial, 'pull', $p.Remote, $local) -AllowFail
        if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $local)) {
            if ($p.Optional) { Log ("optional backup source absent: " + $p.Remote); continue }
            throw "Backup pull failed for $($p.Remote): $($r.Text)"
        }
        $h = Get-LocalHash -Path $local -Algorithm MD5
        $line = "{0}  {1}  (remote {2})" -f $h, $p.Local, $p.Remote
        $hashLines += $line
        Log ("backup " + $line)
        if ($p.Expected -and $h -ne $p.Expected) { throw "Backup hash mismatch for $($p.Remote): got $h expected $($p.Expected)" }
        $devh = Get-DeviceMd5 -Md5Text $pf.Pre['key_md5'] -RemotePath $p.Remote
        if ($devh -and $devh -ne $h) { throw "Read-back mismatch for $($p.Remote): device=$devh local=$h" }
    }
    Save-Text -Path (Join-Path $backupDir 'pulled_files_md5.txt') -Text (($hashLines -join "`n") + "`n")

    $tarPath = Join-Path $backupDir 'var_upgrade.tar'
    $errPath = Join-Path $backupDir 'var_upgrade.tar.stderr.txt'
    if (Test-Path -LiteralPath $tarPath) { Remove-Item -LiteralPath $tarPath -Force }
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $proc = Start-Process -FilePath $Adb -ArgumentList @('-s', $script:DeviceSerial, 'exec-out', 'tar', '-cf', '-', '-C', '/var/upgrade', '.') -RedirectStandardOutput $tarPath -RedirectStandardError $errPath -NoNewWindow -PassThru -Wait
    $ErrorActionPreference = $old
    $tarOk = ($proc.ExitCode -eq 0 -and (Test-Path -LiteralPath $tarPath) -and ((Get-Item -LiteralPath $tarPath).Length -gt 0))
    if ($tarOk) {
        $tarHash = Get-LocalHash -Path $tarPath -Algorithm SHA256
        Log ("backup /var/upgrade tar bytes=" + (Get-Item -LiteralPath $tarPath).Length + " sha256=" + $tarHash)
    } else {
        Log "WARN: adb exec-out tar failed; attempting adb pull directory fallback."
        $tree = Join-Path $backupDir 'var_upgrade_tree'
        if (Test-Path -LiteralPath $tree) { Remove-Item -LiteralPath $tree -Recurse -Force }
        $r = Invoke-Adb -AdbArgs @('-s', $script:DeviceSerial, 'pull', '/var/upgrade', $tree) -AllowFail
        Log $r.Text
        if ($r.Code -ne 0 -or -not (Test-Path -LiteralPath $tree)) { throw "Backup of /var/upgrade failed (tar and pull)." }
    }

    $sumTxt = "BACKUP_OK`nserial=$($script:DeviceSerial)`ntime=$((Get-Date).ToString('o'))`nvar_upgrade_tar_ok=$tarOk`n"
    Save-Text -Path (Join-Path $backupDir 'BACKUP_OK.txt') -Text $sumTxt
    Log "Backup completed: $backupDir"
}

function Invoke-Deploy {
    Assert-PackageIntegrity
    $backupMarker = Join-Path $EvidenceDir 'backup\BACKUP_OK.txt'
    if (-not (Test-Path -LiteralPath $backupMarker)) { throw "Backup marker missing: $backupMarker. Run -Mode Backup first." }
    $pf = Invoke-Preflight
    if (-not $pf.WifiReady) { throw "Wi-Fi not ready (wlan0 has no IP / carrier not up). Connect the robot to 2.4GHz Wi-Fi in the original UI before deploying; leaving custom sair without Wi-Fi risks a reboot loop." }
    if ($pf.Existing.Count -and -not $AllowOverwrite) { throw "Existing target files found and -AllowOverwrite not set." }

    $order = @('xwebd_persist.conf','use_limit_exhausted.mp3','boot_watchdog.sh','xwebd','sair','test.sh')
    foreach ($n in $order) {
        $lp = Join-Path $PackageDir $n
        $remoteNew = "/var/upgrade/$n.zbase_new"
        $r = Invoke-Adb -AdbArgs @('-s', $script:DeviceSerial, 'push', $lp, $remoteNew)
        Log ("pushed " + $n + " -> " + $remoteNew + ": " + $r.Text)
    }

    $md5cmd = 'cd /var/upgrade && md5sum xwebd_persist.conf.zbase_new use_limit_exhausted.mp3.zbase_new boot_watchdog.sh.zbase_new xwebd.zbase_new sair.zbase_new test.sh.zbase_new'
    $mr = Invoke-Sh -Command $md5cmd
    Save-Text -Path (Join-Path $EvidenceDir 'deploy_remote_new_md5.txt') -Text $mr.Text
    foreach ($n in $order) {
        $exp = Get-LocalHash -Path (Join-Path $PackageDir $n) -Algorithm MD5
        $got = Get-DeviceMd5 -Md5Text $mr.Text -RemotePath ("$n.zbase_new")
        if ($got -ne $exp) { throw "Remote .zbase_new hash mismatch for ${n}: device=$got local=$exp" }
    }
    Log "All .zbase_new remote MD5 values match package."

    $chmod = Invoke-Sh -Command 'chmod 755 /var/upgrade/sair.zbase_new /var/upgrade/xwebd.zbase_new /var/upgrade/test.sh.zbase_new /var/upgrade/boot_watchdog.sh.zbase_new; sync'
    $mv = Invoke-Sh -Command 'cd /var/upgrade && mv xwebd_persist.conf.zbase_new xwebd_persist.conf && mv use_limit_exhausted.mp3.zbase_new use_limit_exhausted.mp3 && mv boot_watchdog.sh.zbase_new boot_watchdog.sh && mv xwebd.zbase_new xwebd && mv sair.zbase_new sair && mv test.sh.zbase_new test.sh && sync'
    Log ("chmod/sync: " + $chmod.Text)
    Log ("rename/sync: " + $mv.Text)

    $readMd5 = Invoke-Sh -Command 'cd /var/upgrade && md5sum xwebd_persist.conf use_limit_exhausted.mp3 boot_watchdog.sh xwebd sair test.sh'
    Save-Text -Path (Join-Path $EvidenceDir 'deploy_readback_md5.txt') -Text $readMd5.Text
    foreach ($n in $order) {
        $exp = Get-LocalHash -Path (Join-Path $PackageDir $n) -Algorithm MD5
        $got = Get-DeviceMd5 -Md5Text $readMd5.Text -RemotePath $n
        if ($got -ne $exp) { throw "Readback MD5 mismatch for ${n}: device=$got local=$exp" }
    }
    $persist = Invoke-Sh -Command 'cat /var/upgrade/xwebd_persist.conf'
    if ($persist.Text.Trim() -ne 'telnet=0') { throw "xwebd_persist.conf readback unexpected: '$($persist.Text)'" }
    Log "Readback MD5 for all six files matches; xwebd_persist.conf=telnet=0."
    Save-Text -Path (Join-Path $EvidenceDir 'DEPLOY_OK.txt') -Text ("DEPLOY_OK`nserial=$($script:DeviceSerial)`ntime=$((Get-Date).ToString('o'))`nreboot=$([bool]$Reboot)`n")

    if ($Reboot) {
        Log "Rebooting device..."
        $rr = Invoke-Sh -Command 'sync; reboot' -AllowFail
        Log ("reboot issued: code=" + $rr.Code + " " + $rr.Text)
    } else {
        Log "Files deployed but NOT rebooted. Reboot only after Wi-Fi is confirmed connected."
    }
}

function Invoke-Verify {
    $deadline = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $deadline) {
        $r = Invoke-Adb -AdbArgs @('devices','-l') -AllowFail
        if ($r.Text -match '(?m)^\S+\s+device(\s|$)') { break }
        Start-Sleep -Seconds 5
    }
    Resolve-Device
    $deadline = (Get-Date).AddSeconds(270)
    $up = 0.0
    while ((Get-Date) -lt $deadline) {
        $ur = Invoke-Sh -Command 'cat /proc/uptime' -AllowFail
        $tok = ($ur.Text.Trim() -split '\s+')[0]
        if ([double]::TryParse($tok, [ref]$up) -and $up -ge 150) { break }
        Start-Sleep -Seconds 10
    }
    if ($up -lt 150) { throw "Device did not reach uptime >=150s (last uptime=$up). Inspect via ADB before claiming success." }
    Log ("Device uptime reached " + $up + "s")

    $cmds = [ordered]@{
        ps = 'ps w'
        pids = 'echo -n "sair="; pidof sair; echo -n "xwebd="; pidof xwebd; echo -n "sair_proc="; cat /proc/$(pidof sair)/cmdline 2>/dev/null | tr "\0" " "; echo'
        boot_flags = 'ls -la /var/upgrade/.boot_alive_marker /var/upgrade/.boot_crash_count /var/upgrade/.boot_happened /var/upgrade/.watchdog_triggered /var/upgrade/.boot_recovery_log 2>/dev/null; echo ---; cat /var/upgrade/.boot_crash_count 2>/dev/null; echo; cat /var/upgrade/.boot_recovery_log 2>/dev/null'
        df = 'df -k /var/upgrade'
        xwebd_version = 'busybox wget -qO- http://127.0.0.1:8080/api/version 2>/dev/null; echo'
        proc_tcp = 'cat /proc/net/tcp'
        extra_procs = 'ps w | grep -E "[t]elnetd|[i]pgw|[s]air_agent|[m]usic-web|[d]sh_disp"'
        wlan = 'ifconfig wlan0 2>/dev/null; cat /sys/class/net/wlan0/operstate 2>/dev/null'
        persist = 'cat /var/upgrade/xwebd_persist.conf'
        log_markers = 'for k in asr_engine_init wakeup_init WebSocket; do printf "%s=" "$k"; grep -c "$k" /var/upgrade/xiaozhi.log 2>/dev/null || echo 0; done'
    }
    $res = @{}
    foreach ($k in $cmds.Keys) {
        $r = Invoke-Sh -Command $cmds[$k] -AllowFail
        $res[$k] = $r.Text
        Save-Text -Path (Join-Path $EvidenceDir ("verify_{0}.txt" -f $k)) -Text $r.Text
    }

    $rawStatus = Invoke-Sh -Command 'busybox wget -qO- http://127.0.0.1:8080/api/assistant/status 2>/dev/null' -AllowFail
    $safeStatus = $null
    if ($rawStatus.Text -and $rawStatus.Text.Trim().StartsWith('{')) {
        try {
            $s = $rawStatus.Text | ConvertFrom-Json
            $safeStatus = [ordered]@{
                running = $s.running
                installed = $s.installed
                version = $s.version
                state = $s.state
                activated = $s.activated
                native_running = $s.native_running
            }
            Save-Text -Path (Join-Path $EvidenceDir 'verify_assistant_status_safe.json') -Text ($safeStatus | ConvertTo-Json)
        } catch {
            Save-Text -Path (Join-Path $EvidenceDir 'verify_assistant_status_safe.json') -Text '{"error":"status response was not valid JSON; raw response intentionally not saved"}'
        }
    } else {
        Save-Text -Path (Join-Path $EvidenceDir 'verify_assistant_status_safe.json') -Text '{"error":"no JSON status response"}'
    }

    $pids = $res['pids']
    if ($pids -notmatch 'sair=\d+') { throw "sair process not found after reboot." }
    if ($pids -notmatch 'xwebd=\d+') { throw "xwebd process not found after reboot." }
    if ($pids -notmatch '/var/upgrade/sair') { throw "sair process is not running from /var/upgrade/sair. pids=$pids" }
    if ($res['boot_flags'] -notmatch '\.boot_alive_marker') { throw "boot_alive_marker missing after >=150s uptime." }
    $crash = ($res['boot_flags'] -split "---")[1]
    if ($crash -notmatch '(?m)^0\s*$') { throw "boot_crash_count is not 0: $($res['boot_flags'])" }
    if ($res['extra_procs'].Trim().Length -gt 0) { throw "Unexpected excluded/telnet processes found: $($res['extra_procs'])" }
    if ($res['persist'].Trim() -ne 'telnet=0') { throw "xwebd_persist.conf changed unexpectedly: $($res['persist'])" }
    if ($res['proc_tcp'] -notmatch '0100007F:1F90') { throw "xwebd 8080 is not bound to loopback 127.0.0.1:8080 (expected 0100007F:1F90 in /proc/net/tcp)." }
    if ($res['proc_tcp'] -match '(?m)^\s*\d+:\s+00000000:1F90') { throw "xwebd 8080 is bound to 0.0.0.0 instead of loopback." }
    if ($res['xwebd_version'] -notmatch '1\.6\.3-loopback') { throw "xwebd /api/version did not report 1.6.3-loopback: $($res['xwebd_version'])" }

    $summary = @()
    $summary += "VERIFY_OK time=$((Get-Date).ToString('o')) uptime=$up"
    $summary += ($pids -replace "`r?`n", ' | ')
    $summary += ("xwebd_version=" + $res['xwebd_version'].Trim())
    if ($safeStatus) { $summary += ("assistant_safe=" + ($safeStatus | ConvertTo-Json -Compress)) }
    $summary += ("boot_flags=" + (($res['boot_flags'] -replace "`r?`n", ' | ')))
    $summary += ("extra_processes_present=" + [bool]($res['extra_procs'].Trim().Length -gt 0))
    $summary += "xwebd_bind=loopback(0100007F:1F90) telnet=0"
    $summary += "NOTE: actual robot activation, xiaozhi.me binding, OTA-off and live speech dialogue require user-side verification."
    Save-Text -Path (Join-Path $EvidenceDir 'VERIFY_OK.txt') -Text (($summary -join "`n") + "`n")
    Log ($summary -join "`n")
}

try {
    switch ($Mode) {
        'Preflight' { $null = Invoke-Preflight }
        'Backup'    { Invoke-Backup }
        'Deploy'    { Invoke-Deploy }
        'Verify'    { Invoke-Verify }
    }
    Save-Text -Path (Join-Path $EvidenceDir ("transcript_{0}.txt" -f $Mode)) -Text (($script:Transcript -join "`n") + "`n")
    Log "MODE $Mode completed."
} catch {
    $msg = $_.Exception.Message
    Log ("ERROR: " + $msg)
    Save-Text -Path (Join-Path $EvidenceDir ("transcript_{0}_FAILED.txt" -f $Mode)) -Text (($script:Transcript -join "`n") + "`nERROR: " + $msg + "`n")
    exit 1
}
