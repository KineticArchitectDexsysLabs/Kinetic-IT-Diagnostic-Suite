Import-Module (Join-Path $PSScriptRoot 'KineticToolkit.Common.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'KineticToolkit.Network.psm1') -Force
Import-Module (Join-Path $PSScriptRoot 'KineticToolkit.Hardware.psm1') -Force

function Show-LauncherBanner
{
    Write-Host ""
    Write-Host "Professional Support Diagnostics" -ForegroundColor Cyan
    Write-Host "Conservative repair mode: one action at a time, then re-test." -ForegroundColor Yellow
    Write-Host "" 
}

function Start-KineticScanner
{
    Do
    {
        Clear-Host
        Show-SectionHeader "KINETIC SYSTEM SCANNER"
        Show-LauncherBanner
        Write-Host "1. Run Network Diagnostics"
        Write-Host "2. Run Hardware Diagnostics"
        Write-Host "3. Run Both"
        Write-Host "4. Exit"
        Write-Host ""

        $MainChoice = Read-Host "Select Option"

        switch ($MainChoice)
        {
            1 { Invoke-NetworkDiagnostics }
            2 { Invoke-HardwareDiagnostics }
            3 { Invoke-NetworkDiagnostics; Invoke-HardwareDiagnostics }
            4 { break }
            default { Write-Host "Invalid option. Please try again." }
        }

        if ($MainChoice -ne 4)
        {
            Write-Host ""
            Read-Host "Press Enter to return to menu"
        }
    }
    While ($MainChoice -ne 4)
}

Export-ModuleMember -Function Start-KineticScanner
