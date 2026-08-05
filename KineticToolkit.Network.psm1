Import-Module (Join-Path $PSScriptRoot 'KineticToolkit.Common.psm1') -Force

function Get-RecommendedRepairPlan($GatewayStatus, $InternetStatus, $DNSStatus, $AdapterStatus)
{
    $RepairPlan = @()

    if ($AdapterStatus -eq "FAIL") { $RepairPlan += "RESET_NETWORK_STACK" }
    if ($GatewayStatus -eq "FAIL" -or $InternetStatus -eq "FAIL") { $RepairPlan += "RENEW_DHCP" }
    if ($DNSStatus -eq "FAIL") { $RepairPlan += "FLUSH_DNS" }

    return $RepairPlan
}

function Test-NetworkHealth
{
    $GatewayStatus = "FAIL"
    $InternetStatus = "FAIL"
    $DNSStatus = "FAIL"
    $AdapterStatus = "FAIL"

    $Gateway = (Get-NetIPConfiguration |
        Where-Object { $_.IPv4DefaultGateway } |
        Select-Object -First 1 -ExpandProperty IPv4DefaultGateway |
        Select-Object -ExpandProperty NextHop)

    if ($Gateway)
    {
        if (Test-Connection -ComputerName $Gateway -Count 2 -Quiet)
        {
            $GatewayStatus = "PASS"
        }
    }

    if (Test-Connection -ComputerName 8.8.8.8 -Count 2 -Quiet)
    {
        $InternetStatus = "PASS"
    }

    try
    {
        Resolve-DnsName -Name google.com -ErrorAction Stop | Out-Null
        $DNSStatus = "PASS"
    }
    catch
    {
        $DNSStatus = "FAIL"
    }

    $UpAdapters = Get-NetAdapter | Where-Object Status -eq "Up"
    if ($UpAdapters)
    {
        $AdapterStatus = "PASS"
    }

    return [pscustomobject]@{
        GatewayStatus = $GatewayStatus
        InternetStatus = $InternetStatus
        DNSStatus = $DNSStatus
        AdapterStatus = $AdapterStatus
    }
}

function Write-RepairLogEntry($Action, $PostRepairHealth, $Resolved)
{
    $Summary = "Gateway={0}, Internet={1}, DNS={2}, Adapter={3}" -f `
        $PostRepairHealth.GatewayStatus,
        $PostRepairHealth.InternetStatus,
        $PostRepairHealth.DNSStatus,
        $PostRepairHealth.AdapterStatus

    Write-Host ""
    Write-Host ("{0,-22} {1}" -f "Action:", $Action)
    Write-Host ("{0,-22} {1}" -f "Post-Fix Check:", $Summary)
    Write-Host ("{0,-22} {1}" -f "Issue Resolved:", $(if ($Resolved) { "YES" } else { "NO" }))
}

function Invoke-AutoRecommendedRepair($GatewayStatus, $InternetStatus, $DNSStatus, $AdapterStatus)
{
    $RepairPlan = Get-RecommendedRepairPlan -GatewayStatus $GatewayStatus -InternetStatus $InternetStatus -DNSStatus $DNSStatus -AdapterStatus $AdapterStatus
    $RepairLog = New-Object System.Collections.Generic.List[string]

    if ($RepairPlan.Count -eq 0)
    {
        Write-StatusMessage -Status "PASS" -Message "No automatic repair is required."
        return $RepairLog
    }

    $IsAdmin = Test-IsAdministrator
    if (-not $IsAdmin)
    {
        Write-StatusMessage -Status "WARN" -Message "Automatic repair is skipped because elevated privileges are required for the recommended actions."
        return $RepairLog
    }

    Write-StatusMessage -Status "WARN" -Message "Applying the recommended repair sequence conservatively, one action at a time."
    Show-SectionHeader "REPAIR LOG"
    Write-Host "Audit trail: one action, one post-fix check, then stop."
    Write-Host ""

    foreach ($Action in $RepairPlan)
    {
        switch ($Action)
        {
            "FLUSH_DNS"
            {
                Write-Host "Running: Flush DNS"
                ipconfig /flushdns
                Write-Host "DNS cache cleared."
            }
            "RENEW_DHCP"
            {
                Write-Host "Running: Renew DHCP"
                ipconfig /renew
                Write-Host "DHCP lease renewed."
            }
            "RESET_NETWORK_STACK"
            {
                Write-Host "Running: Reset Network Stack"
                netsh winsock reset
                Write-Host "Network stack reset complete."
            }
        }

        Write-Host "Re-testing network health after the last repair step..."
        $PostRepairHealth = Test-NetworkHealth

        $Resolved = $false
        if ($Action -eq "FLUSH_DNS" -and $PostRepairHealth.DNSStatus -eq "PASS") { $Resolved = $true }
        if ($Action -eq "RENEW_DHCP" -and $PostRepairHealth.GatewayStatus -eq "PASS" -and $PostRepairHealth.InternetStatus -eq "PASS") { $Resolved = $true }
        if ($Action -eq "RESET_NETWORK_STACK" -and $PostRepairHealth.AdapterStatus -eq "PASS") { $Resolved = $true }

        $RepairLog.Add(("Action: {0} | Post-Fix Check: Gateway={1}, Internet={2}, DNS={3}, Adapter={4} | Issue Resolved: {5}" -f $Action, $PostRepairHealth.GatewayStatus, $PostRepairHealth.InternetStatus, $PostRepairHealth.DNSStatus, $PostRepairHealth.AdapterStatus, $(if ($Resolved) { "YES" } else { "NO" })))
        Write-RepairLogEntry -Action $Action -PostRepairHealth $PostRepairHealth -Resolved $Resolved

        if ($Resolved)
        {
            Write-StatusMessage -Status "PASS" -Message "The conservative repair pass cleared the issue."
            return $RepairLog
        }

        Write-StatusMessage -Status "WARN" -Message "The last repair action did not fully clear the issue. Stopping after this conservative pass."
        return $RepairLog
    }

    return $RepairLog
}

function Invoke-NetworkDiagnostics
{
    $GatewayStatus = "FAIL"
    $InternetStatus = "FAIL"
    $DNSStatus = "FAIL"
    $AdapterStatus = "FAIL"
    $RecommendedActions = @()

    Show-SectionHeader "NETWORK ADAPTER INFORMATION"
    Get-NetIPConfiguration |
    Where-Object { $_.IPv4Address } |
    Format-Table InterfaceAlias, IPv4Address, IPv4DefaultGateway

    Show-SectionHeader "GATEWAY TEST"
    $Gateway = (Get-NetIPConfiguration |
        Where-Object { $_.IPv4DefaultGateway } |
        Select-Object -First 1 -ExpandProperty IPv4DefaultGateway |
        Select-Object -ExpandProperty NextHop)

    if ($Gateway)
    {
        if (Test-Connection -ComputerName $Gateway -Count 2 -Quiet)
        {
            $GatewayStatus = "PASS"
            Write-StatusMessage -Status "PASS" -Message "Gateway: ONLINE"
        }
        else
        {
            Write-StatusMessage -Status "FAIL" -Message "Gateway: FAILED"
        }
    }
    else
    {
        Write-StatusMessage -Status "WARN" -Message "Gateway: NOT FOUND"
    }

    Show-SectionHeader "INTERNET TEST"
    if (Test-Connection -ComputerName 8.8.8.8 -Count 2 -Quiet)
    {
        $InternetStatus = "PASS"
        Write-StatusMessage -Status "PASS" -Message "Internet Connection: ONLINE"
    }
    else
    {
        Write-StatusMessage -Status "FAIL" -Message "Internet Connection: FAILED"
    }

    Show-SectionHeader "DNS TEST"
    try
    {
        Resolve-DnsName -Name google.com -ErrorAction Stop | Out-Null
        $DNSStatus = "PASS"
        Write-StatusMessage -Status "PASS" -Message "DNS: WORKING"
    }
    catch
    {
        Write-StatusMessage -Status "FAIL" -Message "DNS: FAILED"
    }

    Show-SectionHeader "ADAPTER SPEED"
    $UpAdapters = Get-NetAdapter | Where-Object Status -eq "Up"
    $UpAdapters | Format-Table Name, LinkSpeed
    if ($UpAdapters)
    {
        $AdapterStatus = "PASS"
    }

    Show-SectionHeader "REPAIR OPTIONS"
    $IsAdmin = Test-IsAdministrator
    if (-not $IsAdmin)
    {
        Write-StatusMessage -Status "WARN" -Message "Warning: Some repair actions require elevated privileges."
    }

    Do
    {
        Write-Host ""
        Write-Host "1. Flush DNS"
        Write-Host "2. Renew DHCP"
        Write-Host "3. Reset Network Stack"
        Write-Host "4. Exit"

        $Choice = Read-Host "Select Option"

        switch ($Choice)
        {
            1
            {
                if (Confirm-RepairAction "Flush DNS")
                {
                    ipconfig /flushdns
                    Write-Host "DNS Cache Cleared"
                }
                else
                {
                    Write-Host "Flush DNS cancelled."
                }
            }
            2
            {
                if (Confirm-RepairAction "Renew DHCP")
                {
                    ipconfig /renew
                    Write-Host "DHCP Renewed"
                }
                else
                {
                    Write-Host "DHCP renew cancelled."
                }
            }
            3
            {
                if (Confirm-RepairAction "Reset Network Stack")
                {
                    netsh winsock reset
                    Write-Host "Network Stack Reset"
                }
                else
                {
                    Write-Host "Network stack reset cancelled."
                }
            }
            4 { break }
            default { Write-Host "Invalid option. Please try again." }
        }
    }
    While ($Choice -ne 4)

    Show-SectionHeader "KINETIC NETWORK SUMMARY"
    Write-Host ""
    Write-Host "[TICKET SUMMARY]"
    Write-SummaryLine -Label "Gateway" -Value $GatewayStatus
    Write-SummaryLine -Label "Internet" -Value $InternetStatus
    Write-SummaryLine -Label "DNS" -Value $DNSStatus
    Write-SummaryLine -Label "Adapter" -Value $AdapterStatus

    $IssueCount = 0
    if ($GatewayStatus -eq "FAIL") { $IssueCount++ }
    if ($InternetStatus -eq "FAIL") { $IssueCount++ }
    if ($DNSStatus -eq "FAIL") { $IssueCount++ }
    if ($AdapterStatus -eq "FAIL") { $IssueCount++ }

    switch ($IssueCount)
    {
        0 { $ImpactLevel = "LOW" }
        1 { $ImpactLevel = "MEDIUM" }
        2 { $ImpactLevel = "HIGH" }
        3 { $ImpactLevel = "CRITICAL" }
        default { $ImpactLevel = "CRITICAL" }
    }

    Write-Host ""
    Write-Host "[IMPACT LEVEL]"
    $BadgeColor = "White"
    switch ($ImpactLevel)
    {
        "LOW" { $BadgeColor = "Green" }
        "MEDIUM" { $BadgeColor = "Yellow" }
        "HIGH" { $BadgeColor = "Red" }
        "CRITICAL" { $BadgeColor = "Magenta" }
        default { $BadgeColor = "Cyan" }
    }
    $BadgeBorder = "[" + ("=" * ($ImpactLevel.Length + 4)) + "]"
    Write-Host $BadgeBorder -ForegroundColor $BadgeColor
    Write-Host ("  " + $ImpactLevel + "  ") -ForegroundColor $BadgeColor
    Write-Host $BadgeBorder -ForegroundColor $BadgeColor
    Write-Host ""
    Write-Host ("{0,-18} {1}" -f "Overall Status:", "")

    if ($GatewayStatus -eq "PASS" -and $InternetStatus -eq "PASS" -and $DNSStatus -eq "PASS" -and $AdapterStatus -eq "PASS")
    {
        Write-StatusBanner -Status "PASS"
        $RecommendedActions = @("No repair needed")
    }
    else
    {
        Write-StatusBanner -Status "FAIL"
        $RecommendedActions = @()

        if ($AdapterStatus -eq "FAIL")
        {
            $RecommendedActions += "3. Reset Network Stack"
            Write-StatusMessage -Status "WARN" -Message "Problem detected: No active network adapter is present or up."
        }

        if ($GatewayStatus -eq "FAIL" -or $InternetStatus -eq "FAIL")
        {
            $RecommendedActions += "2. Renew DHCP"
            Write-StatusMessage -Status "WARN" -Message "Problem detected: Network connectivity beyond the local adapter may be impaired."
        }

        if ($DNSStatus -eq "FAIL")
        {
            $RecommendedActions += "1. Flush DNS"
            Write-StatusMessage -Status "WARN" -Message "Problem detected: DNS failure."
        }
    }

    Write-Host ""
    Show-SectionHeader "RECOMMENDED REPAIRS"
    if ($RecommendedActions.Count -gt 0)
    {
        Write-Host "Primary Recommendation:"
        Write-Badge -Text $RecommendedActions[0] -Color "Green"

        if ($RecommendedActions.Count -gt 1)
        {
            Write-Host "Secondary Recommendations:"
            for ($i = 1; $i -lt $RecommendedActions.Count; $i++)
            {
                Write-Badge -Text $RecommendedActions[$i] -Color "Yellow"
            }
        }
    }
    else
    {
        Write-Badge -Text "No repair needed" -Color "Green"
    }

    Show-SectionHeader "AUTO-APPLIED REPAIR"
    $AutoRepairLog = Invoke-AutoRecommendedRepair -GatewayStatus $GatewayStatus -InternetStatus $InternetStatus -DNSStatus $DNSStatus -AdapterStatus $AdapterStatus
    Export-DiagnosticSummary -GatewayStatus $GatewayStatus -InternetStatus $InternetStatus -DNSStatus $DNSStatus -AdapterStatus $AdapterStatus -ImpactLevel $ImpactLevel -RepairLog $AutoRepairLog
    Write-Host ""
    Write-Host "Network Diagnostic Complete"
}

Export-ModuleMember -Function Invoke-NetworkDiagnostics, Get-RecommendedRepairPlan, Test-NetworkHealth, Write-RepairLogEntry, Invoke-AutoRecommendedRepair
