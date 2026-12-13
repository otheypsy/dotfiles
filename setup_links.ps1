$ErrorActionPreference = 'Stop'

if ($env:OS -ne 'Windows_NT') {
    throw 'Script can only run on Windows.'
}

if ([string]::IsNullOrWhiteSpace($env:APPDATA)) {
    throw 'APPDATA is not set'
}

function Set-DirectoryJunction {
    param (
        [Parameter(Mandatory)]
        [string] $SourcePath,

        [Parameter(Mandatory)]
        [string] $DestinationPath
    )

    $SourcePath = [System.IO.Path]::GetFullPath($SourcePath)
    if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) {
        throw "Junction source directory not found: $SourcePath"
    }

    $parentDirectory = Split-Path -Parent $DestinationPath
    New-Item -ItemType Directory -Path $parentDirectory -Force | Out-Null

    $backupPath = $null
    if (Test-Path -LiteralPath $DestinationPath) {
        $existingItem = Get-Item -LiteralPath $DestinationPath -Force
        $linkTypeProperty = $existingItem.PSObject.Properties['LinkType']
        $targetProperty = $existingItem.PSObject.Properties['Target']

        if ($linkTypeProperty -and $targetProperty -and
            $linkTypeProperty.Value -eq 'Junction' -and
            [System.IO.Path]::GetFullPath([string]@($targetProperty.Value)[0]) -ieq $SourcePath) {
            Write-Host "Already linked: $DestinationPath"
            return
        }

        $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        $backupPath = "$DestinationPath.backup-$timestamp"
        while (Test-Path -LiteralPath $backupPath) {
            $backupPath = "$DestinationPath.backup-$timestamp-$([guid]::NewGuid().ToString('N'))"
        }

        Move-Item -LiteralPath $DestinationPath -Destination $backupPath
        Write-Host "Backed up existing path to $backupPath"
    }

    try {
        New-Item -ItemType Junction -Path $DestinationPath -Target $SourcePath | Out-Null
        Write-Host "Created junction: $DestinationPath -> $SourcePath"
    }
    catch {
        if ($backupPath -and (Test-Path -LiteralPath $backupPath) -and
            -not (Test-Path -LiteralPath $DestinationPath)) {
            Move-Item -LiteralPath $backupPath -Destination $DestinationPath
        }
        throw
    }
}

function Set-FileSymbolicLink {
    param (
        [Parameter(Mandatory)]
        [string] $SourcePath,

        [Parameter(Mandatory)]
        [string] $DestinationPath
    )

    $SourcePath = [System.IO.Path]::GetFullPath($SourcePath)
    if (-not (Test-Path -LiteralPath $SourcePath -PathType Leaf)) {
        throw "Symbolic link source file not found: $SourcePath"
    }

    $parentDirectory = Split-Path -Parent $DestinationPath
    New-Item -ItemType Directory -Path $parentDirectory -Force | Out-Null

    $backupPath = $null
    if (Test-Path -LiteralPath $DestinationPath) {
        $existingItem = Get-Item -LiteralPath $DestinationPath -Force
        $linkTypeProperty = $existingItem.PSObject.Properties['LinkType']
        $targetProperty = $existingItem.PSObject.Properties['Target']

        if ($linkTypeProperty -and $targetProperty -and
            $linkTypeProperty.Value -eq 'SymbolicLink' -and
            [System.IO.Path]::GetFullPath([string]@($targetProperty.Value)[0]) -ieq $SourcePath) {
            Write-Host "Already linked: $DestinationPath"
            return
        }

        $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        $backupPath = "$DestinationPath.backup-$timestamp"
        while (Test-Path -LiteralPath $backupPath) {
            $backupPath = "$DestinationPath.backup-$timestamp-$([guid]::NewGuid().ToString('N'))"
        }

        Move-Item -LiteralPath $DestinationPath -Destination $backupPath
        Write-Host "Backed up existing path to $backupPath"
    }

    try {
        New-Item -ItemType SymbolicLink -Path $DestinationPath -Target $SourcePath | Out-Null
        Write-Host "Created symbolic link: $DestinationPath -> $SourcePath"
    }
    catch {
        if ($backupPath -and (Test-Path -LiteralPath $backupPath) -and
            -not (Test-Path -LiteralPath $DestinationPath)) {
            Move-Item -LiteralPath $backupPath -Destination $DestinationPath
        }
        throw
    }
}

$documentsDirectory = Join-Path $HOME 'Documents'
$junctions = @(
    @{
        Source      = Join-Path $PSScriptRoot 'PowerShell'
        Destination = Join-Path $documentsDirectory 'PowerShell'
    }
    @{
        Source      = Join-Path $PSScriptRoot 'mpv'
        Destination = Join-Path $env:APPDATA 'mpv'
    }
    @{
        Source      = Join-Path $PSScriptRoot '.oh-my-posh'
        Destination = Join-Path $HOME '.oh-my-posh'
    }
)

foreach ($junction in $junctions) {
    Set-DirectoryJunction -SourcePath $junction.Source -DestinationPath $junction.Destination
}

$symbolicLinks = @(
    @{
        Source      = Join-Path $PSScriptRoot '.oh-my-zsh\custom\themes\otheypsy.zsh-theme'
        Destination = Join-Path $HOME '.oh-my-zsh\custom\themes\otheypsy.zsh-theme'
    }
    @{
        Source      = Join-Path $PSScriptRoot '.git-templates\.gitmessage'
        Destination = Join-Path $HOME '.gitmessage'
    }
    @{
        Source      = Join-Path $PSScriptRoot 'yarn\.yarnrc.yml'
        Destination = Join-Path $HOME '.yarnrc.yml'
    }
    @{
        Source      = Join-Path $PSScriptRoot 'yarn\volta_toolchain.txt'
        Destination = Join-Path $HOME 'volta.txt'
    }
)

foreach ($symbolicLink in $symbolicLinks) {
    Set-FileSymbolicLink -SourcePath $symbolicLink.Source -DestinationPath $symbolicLink.Destination
}
