$Fallback7z = Join-Path (Get-Location) '\7z\7zr.exe'
$UserAgent = 'mpv-win-updater'

function Test-AdminAccess {
    $user = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal $user).IsInRole([Security.Principal.WindowsBuiltinRole]::Administrator)
}

function Test-PowershellVersion {
    $version = $PSVersionTable.PSVersion.Major
    Write-Host "Checking PowerShell version -- $version" -ForegroundColor Yellow
    if ($version -le 2) {
        Write-Host "Using PowerShell $version is unsupported. Upgrade your PowerShell.version" -ForegroundColor Red
        throw
    }
}

function Test-YTDLocal {
    $ytp = Get-Command -CommandType Application -ErrorAction Ignore yt-dlp.exe | Select-Object -Last 1
    if (-not $ytp) {
        $ytp = Get-Command -CommandType Application -ErrorAction Ignore youtube-dl.exe | Select-Object -Last 1
    }
    return [bool]($ytp -and ((Split-Path $ytp.Source) -ne (Get-Location)))
}

function Resolve-MachineArch {
    # Reference: http://superuser.com/a/891443
    $FilePath = [System.IO.Path]::Combine((Get-Location).Path, 'mpv.exe')
    [int32]$MACHINE_OFFSET = 4
    [int32]$PE_POINTER_OFFSET = 60

    [byte[]]$data = New-Object -TypeName System.Byte[] -ArgumentList 4096
    $stream = New-Object -TypeName System.IO.FileStream -ArgumentList ($FilePath, 'Open', 'Read')
    $stream.Read($data, 0, 4096) | Out-Null

    # DOS header is 64 bytes, last element, long (4 bytes) is the address of the PE header
    [int32]$PE_HEADER_ADDR = [System.BitConverter]::ToInt32($data, $PE_POINTER_OFFSET)
    [int32]$machineUint = [System.BitConverter]::ToUInt16($data, $PE_HEADER_ADDR + $MACHINE_OFFSET)

    $result = '' | Select-Object FilePath, FileType
    $result.FilePath = $FilePath

    switch ($machineUint) {
        0 { $result.FileType = 'Native' }
        0x014c { $result.FileType = 'i686' } # 32bit
        0x0200 { $result.FileType = 'Itanium' }
        0x8664 { $result.FileType = 'x86_64' } # 64bit
    }

    $stream.Close()
    $result
}

function Get-Archive ($filename, $link) {
    Write-Host 'Downloading' $filename -ForegroundColor Green
    Invoke-WebRequest -Uri $link -user_agent $UserAgent -OutFile $filename
}

function Expand-Archive ($file) {
    $7z = Test-7z
    Write-Host 'Extracting' $file -ForegroundColor Green
    & $7z x -y $file
}

function Test-7z {
    $7z_command = Get-Command -CommandType Application -ErrorAction Ignore 7z.exe | Select-Object -Last 1
    if ($7z_command) {
        return $7z_command.Source
    }
    $7z_dir = Get-ItemPropertyValue -ErrorAction Ignore 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\7-Zip' 'InstallLocation'
    if ($7z_dir -and (Test-Path (Join-Path $7z_dir '7z.exe'))) {
        return Join-Path $7z_dir '7z.exe'
    }
    if (Test-Path $Fallback7z) {
        return $Fallback7z
    }
    return $null
}

function Get-YTDLatest ($plugin, $version) {
    $link = ''
    $plugin_exe = ''
    switch -wildcard ($plugin) {
        'yt-dlp*' {
            Write-Host "Downloading $plugin ($version)" -ForegroundColor Green
            $32bit = ''
            if (-not (Test-Path (Join-Path $env:windir 'SysWow64'))) {
                $32bit = '_x86'
            }
            $link = -join ('https://github.com/yt-dlp/yt-dlp/releases/download/', $version, '/', $plugin, $32bit, '.exe')
            $plugin_exe = -join ($plugin, $32bit, '.exe')
        }
        'youtube-dl' {
            Write-Host "Downloading $plugin ($version)" -ForegroundColor Green
            $link = -join ('https://yt-dl.org/downloads/', $version, '/youtube-dl.exe')
            $plugin_exe = 'youtube-dl.exe'
        }
    }
    Invoke-WebRequest -Uri $link -user_agent $UserAgent -OutFile $plugin_exe
}

function Get-MPVLatest($Arch, $channel) {
    $filename = ''
    $download_link = ''
    switch -wildcard ($channel) {
        'daily' {
            $api_gh = 'https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest'
            $json = Invoke-WebRequest $api_gh -MaximumRedirection 0 -ErrorAction Ignore -UseBasicParsing | ConvertFrom-Json
            $filename = $json.assets | Where-Object { $_.name -match "mpv-$Arch" } | Select-Object -ExpandProperty name
            $download_link = $json.assets | Where-Object { $_.name -match "mpv-$Arch" } | Select-Object -ExpandProperty browser_download_url
        }
        'weekly' {
            $i686_link = 'https://sourceforge.net/projects/mpv-player-windows/rss?path=/32bit'
            $x86_64_link = 'https://sourceforge.net/projects/mpv-player-windows/rss?path=/64bit'
            $x86_64v3_link = 'https://sourceforge.net/projects/mpv-player-windows/rss?path=/64bit-v3'
            $rss_link = ''
            switch ($Arch) {
                i686 { $rss_link = $i686_link }
                x86_64 { $rss_link = $x86_64_link }
                x86_64-v3 { $rss_link = $x86_64v3_link }
            }
            Write-Host 'Fetching RSS feed for mpv' -ForegroundColor Green
            $result = [xml](New-Object System.Net.WebClient).DownloadString($rss_link)
            $latest = $result.rss.channel.item.link[0]
            $temp_name = $latest.split('/')[-2]
            $filename = [System.Uri]::UnescapeDataString($temp_name)
            $download_link = 'https://download.sourceforge.net/mpv-player-windows/' + $filename
        }
    }
    if ($filename -is [array]) {
        return $filename[0], $download_link[0]
    }
    else {
        return $filename, $download_link
    }
}

function Get-YTDLatest ($plugin) {
    switch -wildcard ($plugin) {
        'yt-dlp*' {
            $link = 'https://github.com/yt-dlp/yt-dlp/releases.atom'
            Write-Host 'Fetching RSS feed for ytp-dlp' -ForegroundColor Green
            $resp = [xml](Invoke-WebRequest $link -MaximumRedirection 0 -ErrorAction Ignore -UseBasicParsing).Content
            $link = $resp.feed.entry[0].link.href
            $version = $link.split('/')[-1]
            return $version
        }
        'youtube-dl' {
            $link = 'https://yt-dl.org/downloads/latest/youtube-dl.exe'
            Write-Host 'Fetching RSS feed for youtube-dl' -ForegroundColor Green
            $resp = Invoke-WebRequest $link -MaximumRedirection 0 -ErrorAction Ignore -UseBasicParsing
            $redirect_link = $resp.Headers.Location
            $version = $redirect_link.split('/')[4]
            return $version
        }
    }
}

function Get-FFmpegLatest ($Arch) {
    $api_gh = 'https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest'
    $json = Invoke-WebRequest $api_gh -MaximumRedirection 0 -ErrorAction Ignore -UseBasicParsing | ConvertFrom-Json
    $filename = $json.assets | Where-Object { $_.name -match "ffmpeg-$Arch" } | Select-Object -ExpandProperty name
    $download_link = $json.assets | Where-Object { $_.name -match "ffmpeg-$Arch" } | Select-Object -ExpandProperty browser_download_url
    if ($filename -is [array]) {
        return $filename[0], $download_link[0]
    }
    else {
        return $filename, $download_link
    }
}

function Read-GitFromFile {
    $stripped = mpv --no-config | Select-String 'mpv' | Select-Object -First 1
    $pattern = '-g([a-z0-9-]{7})'
    $stripped -match $pattern
    return $matches[1]
}

function Read-GitFromURL($filename) {
    $pattern = '-git-([a-z0-9-]{7})'
    $filename -match $pattern
    return $matches[1]
}

function Read-DateFromFile {
    $date = (Get-Item ./mpv.exe).LastWriteTimeUtc
    $day = $date.Day.ToString('00')
    $month = $date.Month.ToString('00')
    $year = $date.Year.ToString('0000')
    return "$year$month$day"
}

function Read-DateFromURL($filename) {
    $pattern = 'mpv-[xi864_].*-([0-9]{8})-git-([a-z0-9-]{7})'
    $filename -match $pattern
    return $matches[1]
}

function Update-7z {
    if (-not (Test-7z)) {
        $null = New-Item -ItemType Directory -Force (Split-Path $Fallback7z)
        $download_file = $Fallback7z
        Write-Host 'Downloading 7zr.exe' -ForegroundColor Green
        Invoke-WebRequest -Uri 'https://www.7-zip.org/a/7zr.exe' -user_agent $UserAgent -OutFile $download_file
    }
    else {
        Write-Host '7z already exist. Skipped download' -ForegroundColor Green
    }
}

function Update-MPV {
    $need_download = $false
    $remoteName = ''
    $download_link = ''
    $machine_arch = ''
    $channel = 'daily'

    if (Get-Command mpv) {
        $file_machine_arch = (Resolve-MachineArch).FileType
        $machine_arch = Resolve-MachineArch $file_machine_arch
        $remoteName, $download_link = Get-MPVLatest $machine_arch $channel
        $local_git = Read-GitFromFile
        $local_date = Read-DateFromFile
        $remote_git = Read-GitFromURL $remoteName
        $remote_date = Read-DateFromURL $remoteName
        if ($local_git -match $remote_git) {
            if ($local_date -match $remote_date) {
                Write-Host "You are already using latest mpv build -- $remoteName" -ForegroundColor Green
                $need_download = $false
            }
            else {
                Write-Host 'Newer mpv build available' -ForegroundColor Green
                $need_download = $true
            }
        }
        else {
            Write-Host 'Newer mpv build available' -ForegroundColor Green
            $need_download = $true
        }
    }

    if ($need_download) {
        Get-Archive $remoteName $download_link
        Update-7z
        Expand-Archive $remoteName
    }
}

function Update-YTD {
    if (Test-YTDLocal) {
        try {
            Write-Host 'Running `yt-dlp --update`' -ForegroundColor Green
            yt-dlp --update --ignore-config
        }
        catch {
            Write-Host 'Update command `yt-dlp --update` failed' -ForegroundColor Red
        }
        return
    }
    $yt = Get-YTDLatest
    if ($yt) {
        $latest_release = Get-YTDLatest((Get-Item $yt).BaseName)
        if ((& $yt --version) -match ($latest_release)) {
            Write-Host 'You are already using latest' (Get-Item $yt).BaseName "-- $latest_release" -ForegroundColor Green
        }
        else {
            Write-Host 'Newer' (Get-Item $yt).BaseName 'build available' -ForegroundColor Green
            & $yt --update
        }
    }
}

function Update-FFmpeg {
    $ffmpeg = Get-FFmpegLatest
    if ($ffmpeg -eq 'false') {
        return
    }

    if (Test-Path (Join-Path $env:windir 'SysWow64')) {
        $original_machine_arch = 'x86_64'
        $machine_arch = Resolve-MachineArch $original_machine_arch
    }
    else {
        $machine_arch = 'i686'
    }

    $need_download = $false
    $remote_name, $download_link = Get-FFmpegLatest $machine_arch
    $ffmpeg = (Get-Location).Path + '\ffmpeg.exe'
    $ffmpeg_exist = Test-Path $ffmpeg

    if ($ffmpeg_exist) {
        $ffmpeg_file = .\ffmpeg -version | Select-String 'ffmpeg' | Select-Object -First 1
        $file_pattern_1 = 'git-[0-9]{4}-[0-9]{2}-[0-9]{2}-(?<commit>[a-z0-9]+)' # git-2023-01-02-cc2b1a325
        $file_pattern_2 = 'N-\d+-g(?<commit>[a-z0-9]+)'                         # N-109751-g9a820ec8b
        $file_pattern = $file_pattern_1, $file_pattern_2 -join '|'
        $url_pattern = 'git-([a-z0-9]+)'
        $file_match = [Regex]::Matches($ffmpeg_file, $file_pattern)
        $remote_match = [Regex]::Matches($remote_name, $url_pattern)
        $local_git = $file_match[0].groups['commit'].value
        $remote_git = $remote_match[0].groups[1].value

        if ($local_git -match $remote_git) {
            Write-Host "You are already using latest ffmpeg build -- $remote_name" -ForegroundColor Green
            $need_download = $false
        }
        else {
            Write-Host 'Newer ffmpeg build available' -ForegroundColor Green
            $need_download = $true
        }
    }

    if ($need_download) {
        Get-Archive $remote_name $download_link
        Test-7z
        Expand-Archive $remote_name
    }
}

function Update-All () {
    if (Test-AdminAccess) {
        Write-Host 'Running script with administrator privileges' -ForegroundColor Yellow
    }
    else {
        Write-Host 'Running script without administrator privileges' -ForegroundColor Red
    }

    try {
        Test-PowershellVersion
        # Sourceforge only support TLS 1.2
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $global:progressPreference = 'silentlyContinue'
        Update-MPV
        Update-YTD
        Update-FFmpeg
        Write-Host 'Operation completed' -ForegroundColor Magenta
    }
    catch [System.Exception] {
        Write-Host $_.Exception.Message -ForegroundColor Red
    }
}
