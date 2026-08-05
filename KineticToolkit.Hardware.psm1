Import-Module (Join-Path $PSScriptRoot 'KineticToolkit.Common.psm1') -Force

function Invoke-HardwareDiagnostics
{
    Show-SectionHeader "SYSTEM OVERVIEW"
    $ComputerName = $env:COMPUTERNAME
    Write-CompactInfo -Label "Computer" -Value $ComputerName

    $OS = Get-ComputerInfo
    Write-CompactInfo -Label "OS" -Value $OS.WindowsProductName
    Write-CompactInfo -Label "Version" -Value $OS.WindowsVersion
    Write-Host ""

    $CPU = Get-CimInstance Win32_Processor
    $CPUName = ($CPU | Select-Object -ExpandProperty Name -First 1)
    Write-CompactInfo -Label "Processor" -Value $CPUName

    $RAM = Get-CimInstance Win32_PhysicalMemory |
        Measure-Object Capacity -Sum
    $RAMGB = [math]::Round($RAM.Sum / 1GB, 2)
    Write-CompactInfo -Label "Memory" -Value "$RAMGB GB RAM"

    $GPU = Get-CimInstance Win32_VideoController
    $GPUName = ($GPU | Select-Object -ExpandProperty Name -First 1)
    Write-CompactInfo -Label "Graphics" -Value $GPUName

    $Drives = Get-Volume | Where-Object DriveLetter
    Write-Host ""
    Write-Host "Storage:"
    $Drives |
        Select-Object @{Name = "Drive"; Expression = { $_.DriveLetter } }, @{Name = "Free GB"; Expression = { [math]::Round($_.SizeRemaining / 1GB) } } |
        Format-Table -AutoSize
    Write-Host ""

    Show-SectionHeader "NETWORK TEST"
    $Ping = Test-Connection google.com -Count 2 -Quiet
    if ($Ping)
    {
        Write-StatusMessage -Status "PASS" -Message "Internet: ONLINE"
    }
    else
    {
        Write-StatusMessage -Status "FAIL" -Message "Internet: OFFLINE"
    }

    Show-SectionHeader "KINETIC SYSTEM HEALTH"
    $HealthScore = 0

    if ($CPUName)
    {
        $CPUStatus = "PASS"
        $HealthScore += 20
    }
    else
    {
        $CPUStatus = "FAIL"
    }

    if ($RAMGB -ge 8)
    {
        $RAMStatus = "PASS"
        $HealthScore += 20
    }
    else
    {
        $RAMStatus = "WARNING"
    }

    if ($GPUName)
    {
        $GPUStatus = "PASS"
        $HealthScore += 20
    }
    else
    {
        $GPUStatus = "FAIL"
    }

    $StorageStatus = "PASS"
    foreach ($Drive in $Drives)
    {
        if (($Drive.SizeRemaining / 1GB) -lt 50)
        {
            $StorageStatus = "WARNING"
        }
    }

    if ($StorageStatus -eq "PASS") { $HealthScore += 20 } else { $HealthScore += 10 }
    if ($Ping) { $NetworkStatus = "PASS"; $HealthScore += 20 } else { $NetworkStatus = "FAIL" }

    Write-Host ""
    Write-SummaryLine -Label "CPU" -Value $CPUStatus
    Write-SummaryLine -Label "RAM" -Value $RAMStatus
    Write-SummaryLine -Label "GPU" -Value $GPUStatus
    Write-SummaryLine -Label "Storage" -Value $StorageStatus
    Write-SummaryLine -Label "Network" -Value $NetworkStatus
    Write-Host ""
    Write-Host ("{0,-18} {1}" -f "SYSTEM SCORE:", "$HealthScore / 100")

    if ($HealthScore -ge 90) { Write-StatusMessage -Status "PASS" -Message "STATUS: EXCELLENT" }
    elseif ($HealthScore -ge 70) { Write-StatusMessage -Status "PASS" -Message "STATUS: GOOD" }
    elseif ($HealthScore -ge 50) { Write-StatusMessage -Status "WARN" -Message "STATUS: WARNING" }
    else { Write-StatusMessage -Status "FAIL" -Message "STATUS: NEEDS ATTENTION" }

    Show-SectionHeader "KINETIC RECOMMENDATIONS"
    if ($StorageStatus -eq "WARNING")
    {
        Write-Host "[!] Storage:"
        Write-Host "Low disk space detected."
        Write-Host "Recommendation: Free up storage space."
    }

    if ($NetworkStatus -eq "PASS")
    {
        Write-Host "[+] Network:"
        Write-Host "Internet connection healthy."
    }

    Show-SectionHeader "KINETIC HARDWARE TELEMETRY"
    $Sensors = Get-CimInstance -Namespace root/OpenHardwareMonitor -ClassName Sensor -ErrorAction SilentlyContinue
    if ($Sensors)
    {
        Write-Host "Sensor Link: ONLINE"
        Write-Host ""
        Write-Host "Temperatures:"
        $Temps = $Sensors | Where-Object { $_.SensorType -eq "Temperature" }
        foreach ($Temp in $Temps)
        {
            Write-Host "$($Temp.Name): $([math]::Round($Temp.Value, 1)) C"
        }

        Write-Host ""
        Write-Host "Clocks:"
        $Clocks = $Sensors | Where-Object { $_.SensorType -eq "Clock" }
        foreach ($Clock in $Clocks)
        {
            Write-Host "$($Clock.Name): $([math]::Round($Clock.Value, 0)) MHz"
        }

        Write-Host ""
        Write-Host "Fans:"
        $Fans = $Sensors | Where-Object { $_.SensorType -eq "Fan" }
        foreach ($Fan in $Fans)
        {
            Write-Host "$($Fan.Name): $([math]::Round($Fan.Value, 0)) RPM"
        }
    }
    else
    {
        Write-Host "Sensor Link: OFFLINE"
        Write-Host "Start LibreHardwareMonitor with sensors enabled."
    }

    Show-SectionHeader "KINETIC ADVANCED DIAGNOSTICS"
    Write-Host ""
    Write-Host "Disk Health:"
    $DiskHealth = Get-CimInstance Win32_DiskDrive
    foreach ($Disk in $DiskHealth)
    {
        Write-Host "$($Disk.Model): $($Disk.Status)"
    }

    Write-Host ""
    Write-Host "System Uptime:"
    $Boot = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    $Up = (Get-Date) - $Boot
    Write-Host "$($Up.Days) Days $($Up.Hours) Hours"

    Write-Host ""
    Write-Host "Top Memory Usage:"
    Get-Process |
        Sort-Object WorkingSet -Descending |
        Select-Object -First 5 Name, @{Name = "RAM_MB"; Expression = { [math]::Round($_.WorkingSet / 1MB) }} |
        Format-Table -AutoSize

    Write-Host ""
    Write-Host "================================="
    Write-Host " KINETIC SCAN COMPLETE"
    Write-Host "================================="
}

Export-ModuleMember -Function Invoke-HardwareDiagnostics
