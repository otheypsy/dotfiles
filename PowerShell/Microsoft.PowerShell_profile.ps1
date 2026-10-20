Import-Module -Name Terminal-Icons
Import-Module -Name Custom\OtheyHelpers

# --- PSReadLine --- #
. $HOME\Documents\PowerShell\Scripts\Custom\PSReadLineSetup.ps1

# --- Completions --- #
Import-Module PSCompletions
. $HOME\Documents\PowerShell\Scripts\Custom\MPVCompletions.ps1

# --- oh-my-posh Config --- #
if ((Get-Host).ui.rawui.windowsize.width -gt 110) {
    $env:WIDE_WINDOW = $true
}
oh-my-posh init pwsh --config ~/.oh-my-posh/themes/otheypsy.omp.json | Invoke-Expression
