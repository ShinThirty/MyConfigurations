# What a Windows update can quietly reset: the section 5 settings, Edge's removal, Helium's
# policies, link handlers and new tab page, KeePassXC's settings and Run entry, the GlazeWM
# workspace number's place in the tray, the display scale, the Run entries apps put back, and
# SECURITY.md's firewall, Defender, share name and ssh key exchange

@{
    Update = {
        Write-Step 'Settings'
        $p = 'HKLM:\SOFTWARE\Policies\Microsoft'
        $expected = [ordered]@{
            # 5.1
            'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' = @{ RealTimeIsUniversal = 1 }
            'HKLM:\SYSTEM\CurrentControlSet\Control\Power' = @{ HibernateEnabled = 0 }
            'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' = @{ HiberbootEnabled = 0 }
            'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' = @{ LongPathsEnabled = 1 }
            # sudo config --enable disableInput
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Sudo' = @{ Enabled = 2 }
            # 5.2
            'HKLM:\SYSTEM\CurrentControlSet\Control\Keyboard Layout' = @{ 'Scancode Map' = '00000000000000000300000001003A003A00010000000000' }
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' = @{ AppsUseLightTheme = 0; SystemUsesLightTheme = 0 }
            "$p\Windows\Personalization" = @{ LockScreenImage = "$env:APPDATA\Microsoft\Windows\Themes\TranscodedWallpaper"; NoChangingLockScreen = 1 }
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel' = @{ '{645FF040-5081-101B-9F08-00AA002F954E}' = 1 }
            # TaskbarLocation 1: the taskbar at the top
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' = @{ HideFileExt = 0; TaskbarLocation = 1 }
            'HKCU:\Control Panel\Mouse' = @{ MouseSpeed = '0'; MouseThreshold1 = '0'; MouseThreshold2 = '0' }
            'HKCU:\Control Panel\Keyboard' = @{ KeyboardDelay = '0'; InitialKeyboardIndicators = '2' }
            'Registry::HKEY_USERS\.DEFAULT\Control Panel\Keyboard' = @{ InitialKeyboardIndicators = '2147483650' }
            'HKCU:\Control Panel\Accessibility\StickyKeys' = @{ Flags = '506' }
            # 5.3
            "$p\Windows\DataCollection" = @{ AllowTelemetry = 0; DoNotShowFeedbackNotifications = 1 }
            "$p\Windows\Windows Error Reporting" = @{ Disabled = 1 }
            "$p\Windows\AdvertisingInfo" = @{ DisabledByGroupPolicy = 1 }
            "$p\Windows\System" = @{ PublishUserActivities = 0; UploadUserActivities = 0 }
            "$p\Windows\CloudContent" = @{ DisableWindowsConsumerFeatures = 1 }
            'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' = @{ DisableTailoredExperiencesWithDiagnosticData = 1 }
            'HKCU:\Software\Policies\Microsoft\Windows\Explorer' = @{ DisableSearchBoxSuggestions = 1 }
            # 5.3 and 5.5
            "$p\Edge" = @{ DiagnosticData = 0; StartupBoostEnabled = 0; BackgroundModeEnabled = 0 }
            # 5.4
            "$p\Windows\WindowsUpdate" = @{ ExcludeWUDriversInQualityUpdate = 1 }
            # 5.5
            'HKCU:\System\GameConfigStore' = @{ GameDVR_Enabled = 0 }
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' = @{ AppCaptureEnabled = 0 }
            "$p\Windows\GameDVR" = @{ AllowGameDVR = 0 }
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' = @{
                SoftLandingEnabled = 0; 'SubscribedContent-338389Enabled' = 0; SystemPaneSuggestionsEnabled = 0
                'SubscribedContent-310093Enabled' = 0; 'SubscribedContent-338387Enabled' = 0; RotatingLockScreenOverlayEnabled = 0
            }
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' = @{ ScoobeSystemSettingEnabled = 0 }
        }
        $drift = [System.Collections.Generic.List[string]]::new()
        foreach ($key in $expected.Keys) {
            $actual = Get-ItemProperty $key -ErrorAction SilentlyContinue
            foreach ($name in $expected[$key].Keys) {
                $want = $expected[$key][$name]
                $value = $actual.$name
                if ($value -is [byte[]]) { $value = [Convert]::ToHexString($value) }
                if ($value -ne $want) { $drift.Add("$key\$name is $($value ?? 'missing'), expected $want (section 5)") }
            }
        }
        # Section 5.5's wake timers, which belong to the active power plan
        if ((powercfg /q SCHEME_CURRENT SUB_SLEEP RTCWAKE) -match 'Current (AC|DC) Power Setting Index: 0x0*[1-9a-f]') {
            $drift.Add('wake timers are on in the power plan, so scheduled tasks can wake the PC from sleep (section 5.5)')
        }
        if ((Get-Service DiagTrack).StartType -ne 'Disabled') { $drift.Add('the DiagTrack service is no longer disabled (section 5.3)') }
        if ([Environment]::GetEnvironmentVariable('POWERSHELL_TELEMETRY_OPTOUT', 'User') -ne '1') {
            $drift.Add('POWERSHELL_TELEMETRY_OPTOUT is no longer set (section 5.3)')
        }
        if (Test-Path "$HOME\scoop\apps\helium") {
            & "$repo\helium\apply-policies.ps1" -Check | ForEach-Object { $drift.Add("Helium's policy $_ (rerun helium\apply-policies.ps1 elevated, section 12.1)") }
            & "$repo\helium\fix-handlers.ps1" -Check | ForEach-Object { $drift.Add("$_ opens Helium without its profile folder (rerun helium\fix-handlers.ps1, section 12.1)") }
            & "$repo\helium\apply-preferences.ps1" -Check | ForEach-Object { $drift.Add("Helium's $_ (rerun helium\apply-preferences.ps1 with Helium closed, section 12.1)") }
        }
        if (Test-Path "$HOME\scoop\apps\keepassxc") {
            & "$repo\keepassxc\apply-settings.ps1" -Check | ForEach-Object { $drift.Add("KeePassXC's $_ (rerun keepassxc\apply-settings.ps1, section 10)") }
        }
        if (Test-Path "$env:LOCALAPPDATA\workspace-tray\workspace-tray.exe") {
            $icon = Get-ChildItem 'HKCU:\Control Panel\NotifyIconSettings' | Get-ItemProperty | Where-Object ExecutablePath -like '*\workspace-tray.exe'
            if ($icon.IsPromoted -ne 1) {
                $drift.Add('the GlazeWM workspace number is in the tray''s overflow: Settings > Personalization > Taskbar > Other system tray icons (section 9)')
            }
        }
        # Section 9's 100% scale. AppliedDPI is the scale Windows applied at sign-in
        if ((Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics').AppliedDPI -ne 96) {
            $drift.Add('the display scale isn''t 100%: Settings > System > Display > Scale, then sign out (section 9)')
        }
        $tips = @(Get-ScheduledTask -TaskPath '\SoftLanding\*' -ErrorAction SilentlyContinue | Where-Object State -ne 'Disabled')
        if ($tips) { $drift.Add("$($tips.Count) \SoftLanding\ tip tasks are enabled (section 5.5)") }
        $runNames = 'HKCU:', 'HKLM:' | ForEach-Object { (Get-Item "$_\Software\Microsoft\Windows\CurrentVersion\Run").GetValueNames() }
        $unwanted = [ordered]@{ 'Logitech Download Assistant' = '5.4'; 'MicrosoftEdgeAutoLaunch_*' = '5.5' }
        foreach ($pattern in $unwanted.Keys) {
            $runNames | Where-Object { $_ -like $pattern } | ForEach-Object { $drift.Add("the Run key has $_ again (section $($unwanted[$pattern]))") }
        }
        # Section 12.1 uninstalls Edge; its policies above stay for when an update puts it back
        if (Test-Path "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe") {
            $drift.Add('Edge is installed again: uninstall it and remove what it leaves (section 12.1)')
        }
        if ($drift) {
            Write-Warn "$($drift.Count) changed, listed below"
            $drift | ForEach-Object { $todo.Add("Reset: $_") }
        } else {
            Write-Ok 'all as set'
        }

        # SECURITY.md sections 2 and 4. Defender's status is missing when another antivirus replaced it.
        $insecure = [System.Collections.Generic.List[string]]::new()
        Get-NetFirewallProfile | Where-Object Enabled -eq 'False' | ForEach-Object {
            $insecure.Add("the firewall is off for $($_.Name) networks: Windows Security > Firewall & network protection (SECURITY.md section 2)")
        }
        $defender = Get-MpComputerStatus -ErrorAction SilentlyContinue
        if ($defender -and -not $defender.RealTimeProtectionEnabled) {
            $insecure.Add("Defender's real-time protection is off: Windows Security > Virus & threat protection (SECURITY.md section 4)")
        }
        # Section 3: a mapped share's name in the hosts file, and LLMNR and NetBIOS off, so Windows doesn't
        # ask the whole network for it. A name with a dot, or an address, goes to DNS instead.
        $hostsNames = Get-Content "$env:SystemRoot\System32\drivers\etc\hosts" | ForEach-Object { ($_ -replace '#.*').Trim() -split '\s+' | Select-Object -Skip 1 }
        Get-SmbMapping -ErrorAction SilentlyContinue | ForEach-Object { ($_.RemotePath -split '\\')[2] } |
            Where-Object { $_ -notmatch '[.:]' -and $_ -notin $hostsNames } | Sort-Object -Unique | ForEach-Object {
                $insecure.Add("$_, a mapped share's host, isn't in the hosts file, so Windows asks the whole network for it (SECURITY.md section 3)")
            }
        if ((Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' -ErrorAction SilentlyContinue).EnableMulticast -ne 0) {
            $insecure.Add("LLMNR is on, asking the whole network for names DNS doesn't know (SECURITY.md section 3)")
        }
        $up = @(Get-NetAdapter | Where-Object Status -eq Up)
        $up | ForEach-Object {
            $netbt = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces\Tcpip_$($_.InterfaceGuid)" -ErrorAction SilentlyContinue
            if ($netbt -and $netbt.NetbiosOptions -ne 2) {
                $insecure.Add("NetBIOS is on for $($_.Name), asking the whole network for names DNS doesn't know (SECURITY.md section 3)")
            }
        }
        # And the SMB client speaks only SMB 2 or later, signed, with no guest logins: Windows 11 24H2's
        # defaults, which nothing sets here. An SMB 1 driver set to Disabled (Start 4) can't be used.
        $smb = Get-SmbClientConfiguration -ErrorAction SilentlyContinue
        if ($smb -and -not $smb.RequireSecuritySignature) {
            $insecure.Add('the SMB client no longer requires signing, so a device in between can change what''s read from a share: Set-SmbClientConfiguration -RequireSecuritySignature $true, elevated (SECURITY.md section 3)')
        }
        if ($smb.EnableInsecureGuestLogons) {
            $insecure.Add('the SMB client allows guest logins, which can''t be signed: Set-SmbClientConfiguration -EnableInsecureGuestLogons $false, elevated (SECURITY.md section 3)')
        }
        if ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\mrxsmb10' -ErrorAction SilentlyContinue).Start -notin $null, 4) {
            $insecure.Add('the SMB 1 client is installed: Disable-WindowsOptionalFeature -Online -FeatureName SMB1Protocol, elevated, then restart (SECURITY.md section 3)')
        }
        # MIGRATION.windows.md section 5.6: every lookup over TLS, with no plain fallback, to each DNS server a
        # connected adapter has. DotFlags 4 is what its netsh line writes; fec0:0:0:ffff:: are Windows' placeholders.
        $dnscache = 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters'
        $dnsParams = Get-ItemProperty $dnscache
        if ($dnsParams.EnableDot -ne 1 -or $dnsParams.EnableAutoDoh -ne 0) {
            $insecure.Add('DNS over TLS is off, or DNS over HTTPS back on: rerun section 5.6''s netsh lines, elevated (MIGRATION.windows.md section 5.6)')
        }
        if ($up) {
            Get-DnsClientServerAddress -InterfaceIndex $up.ifIndex -ErrorAction SilentlyContinue | ForEach-Object {
                $alias = $_.InterfaceAlias
                $_.ServerAddresses | Where-Object { $_ -notlike 'fec0:0:0:ffff::*' } | ForEach-Object {
                    $server = Get-ItemProperty -LiteralPath "$dnscache\DohWellKnownServers\$_" -ErrorAction SilentlyContinue
                    if (-not $server.DotHost -or $server.DotFlags -ne 4) {
                        $insecure.Add("$_, a DNS server on $alias, gets lookups in plain text: give it a TLS host as section 5.6 does, elevated (MIGRATION.windows.md section 5.6)")
                    }
                }
            }
        }
        # SECURITY.md section 11: the ssh git uses, scoop's openssh, offers a post-quantum key exchange first
        # unless a KexAlgorithms line says otherwise. An ssh that stops at its config connects nowhere: its
        # error names the line. "$_" turns stderr's records into text
        $sshCommand = git config --get core.sshCommand
        $ssh = $sshCommand -replace ' .*' -replace '^~', $HOME
        if (-not ($ssh -and (Test-Path $ssh))) {
            $insecure.Add($sshCommand ? "git's ssh, $sshCommand, isn't installed: scoop install openssh (SECURITY.md section 11)" : "git has no core.sshCommand, which git\gitconfig.windows sets (SECURITY.md section 5)")
        } else {
            $sshConf = @(& $ssh -G github.com 2>&1 | ForEach-Object { "$_" })
            if ($LASTEXITCODE -ne 0) {
                $why = ($sshConf | Where-Object { $_ -match ' line \d+: ' } | Select-Object -First 1) ?? ($sshConf | Select-Object -First 1)
                $insecure.Add("git's ssh stops at its config, so git connects nowhere: $why (SECURITY.md section 11)")
            } else {
                $kex = (($sshConf | Where-Object { $_ -like 'kexalgorithms *' }) -split '[ ,]')[1]
                if ($kex -notmatch '^(mlkem|sntrup)') {
                    $insecure.Add("git's ssh, $sshCommand, offers github.com $($kex ? $kex : 'no key exchange') first, which isn't post-quantum: an ssh without one (-Q kex), or a KexAlgorithms line in ~\.ssh\config or $env:ProgramData\ssh\ssh_config puts it there (SECURITY.md section 11)")
                }
            }
        }
        if ($insecure) {
            Write-Warn "$($insecure.Count) of SECURITY.md's settings not as it says, listed below"
            $insecure | ForEach-Object { $todo.Add("Security: $_") }
        } else {
            Write-Ok "the firewall and Defender are on, LLMNR and NetBIOS off, SMB signed, DNS over TLS, and git's ssh post-quantum"
        }
    }
}
