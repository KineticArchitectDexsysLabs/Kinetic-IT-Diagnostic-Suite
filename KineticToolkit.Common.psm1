function Show-CenteredHeader($Title)
{
    $Width = $Host.UI.RawUI.WindowSize.Width
    $Padding = [Math]::Max(0, [Math]::Floor(($Width - $Title.Length) / 2))
    Write-Host ""
    Write-Host ("=" * $Width)
    Write-Host (" " * $Padding + $Title)
    Write-Host ("=" * $Width)
}

function Show-SectionHeader($Title)
{
    Show-CenteredHeader $Title
}

function Write-StatusMessage($Status, $Message)
{
    switch ($Status)
    {
        "PASS" { Write-Host $Message -ForegroundColor Green }
        "FAIL" { Write-Host $Message -ForegroundColor Red }
        "WARN" { Write-Host $Message -ForegroundColor Yellow }
        default { Write-Host $Message -ForegroundColor Cyan }
    }
}

function Test-IsAdministrator
{
    $Identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal = New-Object Security.Principal.WindowsPrincipal($Identity)
    return $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Confirm-RepairAction($ActionName)
{
    $Response = Read-Host "Proceed with $ActionName? (Y/N)"
    return $Response -match '^(Y|YES)$'
}

function Export-DiagnosticSummary($GatewayStatus, $InternetStatus, $DNSStatus, $AdapterStatus, $ImpactLevel, $RepairLog = @())
{
    $ExportPath = Join-Path $PWD "KineticDiagnosticSummary.txt"
    $AuditTimestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $Lines = @(
        "KINETIC SYSTEM SCANNER SUMMARY",
        "===============================",
        "Audit Timestamp: $AuditTimestamp",
        "Gateway: $GatewayStatus",
        "Internet: $InternetStatus",
        "DNS: $DNSStatus",
        "Adapter: $AdapterStatus",
        "Impact Level: $ImpactLevel",
        "",
        "REPAIR LOG",
        "-----------"
    )

    if ($RepairLog.Count -gt 0)
    {
        foreach ($Entry in $RepairLog)
        {
            $Lines += $Entry
        }
    }
    else
    {
        $Lines += "No automated repair actions were executed."
    }

    $Lines | Out-File -FilePath $ExportPath -Encoding UTF8
    Write-Host ""
    Write-Host "Summary exported to: $ExportPath"
}

function Write-StatusBanner($Status)
{
    $Message = ""
    $Color = "White"

    switch ($Status)
    {
        "PASS"
        {
            $Message = "NETWORK HEALTHY"
            $Color = "Green"
        }
        "FAIL"
        {
            $Message = "NETWORK ISSUES DETECTED"
            $Color = "Red"
        }
        default
        {
            $Message = $Status
            $Color = "Cyan"
        }
    }

    $Padding = 4
    $Border = "=" * ($Message.Length + ($Padding * 2))
    Write-Host ""
    Write-Host $Border -ForegroundColor $Color
    Write-Host (" " * $Padding + $Message) -ForegroundColor $Color
    Write-Host $Border -ForegroundColor $Color
}

function Write-CompactInfo($Label, $Value)
{
    Write-Host ("{0,-14} {1}" -f $Label, $Value)
}

function Write-Badge($Text, $Color)
{
    $Border = "[" + ("=" * ($Text.Length + 4)) + "]"
    Write-Host ""
    Write-Host $Border -ForegroundColor $Color
    Write-Host ("  " + $Text + "  ") -ForegroundColor $Color
    Write-Host $Border -ForegroundColor $Color
}

function Write-SummaryLine($Label, $Value)
{
    $RoundedLabel = "{0,-18}" -f $Label
    $Color = "White"

    switch ($Value)
    {
        "PASS" { $Color = "Green" }
        "FAIL" { $Color = "Red" }
        "WARN" { $Color = "Yellow" }
        "LOW" { $Color = "Green" }
        "MEDIUM" { $Color = "Yellow" }
        "HIGH" { $Color = "Red" }
        "CRITICAL" { $Color = "Magenta" }
        default { $Color = "Cyan" }
    }

    Write-Host ("{0} {1}" -f $RoundedLabel, $Value) -ForegroundColor $Color
}

Export-ModuleMember -Function Show-CenteredHeader, Show-SectionHeader, Write-StatusMessage, Test-IsAdministrator, Confirm-RepairAction, Export-DiagnosticSummary, Write-StatusBanner, Write-CompactInfo, Write-Badge, Write-SummaryLine
