$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($env:APPDATA)) {
    throw 'APPDATA is not set; cannot locate the VS Code user directory.'
}

$userDataDirectory = Join-Path $env:APPDATA 'Code\User'
$extensionListPath = Join-Path $PSScriptRoot 'extensions.txt'
$configFiles = @('keybindings.json', 'settings.json')

if (-not (Test-Path -LiteralPath $extensionListPath -PathType Leaf)) {
    throw "Extension list not found: $extensionListPath"
}

foreach ($fileName in $configFiles) {
    $sourcePath = Join-Path $PSScriptRoot $fileName
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "VS Code configuration file not found: $sourcePath"
    }
}

New-Item -ItemType Directory -Path $userDataDirectory -Force | Out-Null

foreach ($fileName in $configFiles) {
    $sourcePath = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot $fileName))
    $destinationPath = Join-Path $userDataDirectory $fileName

    if (Test-Path -LiteralPath $destinationPath) {
        $existingItem = Get-Item -LiteralPath $destinationPath -Force
        $linkTypeProperty = $existingItem.PSObject.Properties['LinkType']
        $targetProperty = $existingItem.PSObject.Properties['Target']
        if ($linkTypeProperty -and $targetProperty -and
            $linkTypeProperty.Value -eq 'SymbolicLink' -and
            [System.IO.Path]::GetFullPath([string]$targetProperty.Value) -ieq $sourcePath) {
            Write-Host "$fileName is already linked."
            continue
        }

        $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        $backupPath = "$destinationPath.backup-$timestamp"
        Move-Item -LiteralPath $destinationPath -Destination $backupPath
        Write-Host "Backed up existing $fileName to $backupPath"
    }

    try {
        New-Item -ItemType SymbolicLink -Path $destinationPath -Target $sourcePath | Out-Null
        Write-Host "Linked $fileName to $sourcePath"
    }
    catch {
        if ($backupPath -and (Test-Path -LiteralPath $backupPath) -and
            -not (Test-Path -LiteralPath $destinationPath)) {
            Move-Item -LiteralPath $backupPath -Destination $destinationPath
        }
        throw
    }
    finally {
        Remove-Variable -Name backupPath -ErrorAction SilentlyContinue
    }
}

$codeCommand = Get-Command code -ErrorAction Stop
$listedExtensions = Get-Content -LiteralPath $extensionListPath |
    ForEach-Object { $_.Trim() } |
    Where-Object { $_ -and -not $_.StartsWith('#') }
$installedExtensions = @(& $codeCommand.Source --list-extensions)
if ($LASTEXITCODE -ne 0) {
    throw "Unable to list installed VS Code extensions (exit code $LASTEXITCODE)."
}

foreach ($extension in $listedExtensions) {
    if ($installedExtensions -contains $extension) {
        Write-Host "Extension: $extension  Already Installed" -ForegroundColor Blue
        continue
    }

    Write-Host "Extension: $extension  Installing" -ForegroundColor Green
    & $codeCommand.Source --install-extension $extension
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install VS Code extension '$extension' (exit code $LASTEXITCODE)."
    }
}
