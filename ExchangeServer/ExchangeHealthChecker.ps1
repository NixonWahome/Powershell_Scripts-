# ExchangeHealthChecker.ps1
# Comprehensive health check for Exchange Server (On-Premises)

param(
    [string]$ServerName = $env:COMPUTERNAME,
    [string]$ReportPath = "C:\Reports\ExchangeHealth_$(Get-Date -Format 'yyyyMMdd').html"
)

# Import Exchange module
if (!(Get-Module -Name ExchangeServerManagement -ListAvailable)) {
    Add-PSSnapin Microsoft.Exchange.Management.PowerShell.SnapIn
}

function Get-ExchangeHealthStatus {
    [CmdletBinding()]
    param(
        [string]$ServerName
    )
    
    $healthReport = @()
    
    # 1. Check Services
    $services = @("MSExchangeADTopology", "MSExchangeDelivery", "MSExchangeFrontendTransport", 
                  "MSExchangeImap4", "MSExchangePOP3", "MSExchangeServiceHost", "MSExchangeTransport")
    
    foreach ($service in $services) {
        $serviceStatus = Get-Service -Name $service -ComputerName $ServerName -ErrorAction SilentlyContinue
        $healthReport += [PSCustomObject]@{
            Component = "Service"
            Name = $service
            Status = if ($serviceStatus.Status -eq "Running") { "Healthy" } else { "Critical" }
            Details = $serviceStatus.Status
            Timestamp = Get-Date
        }
    }
    
    # 2. Check Database Mount Status
    $databases = Get-MailboxDatabase -Server $ServerName -Status
    foreach ($db in $databases) {
        $healthReport += [PSCustomObject]@{
            Component = "Database"
            Name = $db.Name
            Status = if ($db.Mounted) { "Healthy" } else { "Critical" }
            Details = "Mounted: $($db.Mounted)"
            Timestamp = Get-Date
        }
    }
    
    # 3. Check Queue Status
    $queues = Get-Queue -Server $ServerName
    $stuckQueues = $queues | Where-Object { $_.MessageCount -gt 50 -and $_.Status -eq "Retry" }
    
    $healthReport += [PSCustomObject]@{
        Component = "Transport"
        Name = "Queue Health"
        Status = if ($stuckQueues.Count -eq 0) { "Healthy" } else { "Warning" }
        Details = "$($stuckQueues.Count) stuck queues found"
        Timestamp = Get-Date
    }
    
    # 4. Check Disk Space
    $disks = Get-WmiObject Win32_LogicalDisk -ComputerName $ServerName -Filter "DriveType=3"
    foreach ($disk in $disks) {
        $freePercent = ($disk.FreeSpace / $disk.Size) * 100
        $healthReport += [PSCustomObject]@{
            Component = "Storage"
            Name = "Disk $($disk.DeviceID)"
            Status = if ($freePercent -lt 10) { "Critical" } elseif ($freePercent -lt 20) { "Warning" } else { "Healthy" }
            Details = "$([math]::Round($freePercent,2))% free"
            Timestamp = Get-Date
        }
    }
    
    return $healthReport
}

# Generate Report
$healthData = Get-ExchangeHealthStatus -ServerName $ServerName

# Create HTML Report
$html = @"
<!DOCTYPE html>
<html>
<head>
    <title>Exchange Server Health Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        table { border-collapse: collapse; width: 100%; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #4CAF50; color: white; }
        tr:nth-child(even) { background-color: #f2f2f2; }
        .Critical { background-color: #ffcccc; }
        .Warning { background-color: #fff3cd; }
        .Healthy { background-color: #d4edda; }
    </style>
</head>
<body>
    <h1>Exchange Server Health Report</h1>
    <p>Generated: $(Get-Date)</p>
    <p>Server: $ServerName</p>
    <table>
        <tr>
            <th>Component</th>
            <th>Name</th>
            <th>Status</th>
            <th>Details</th>
            <th>Timestamp</th>
        </tr>
"@

foreach ($item in $healthData) {
    $html += "<tr class='$($item.Status)'>
        <td>$($item.Component)</td>
        <td>$($item.Name)</td>
        <td>$($item.Status)</td>
        <td>$($item.Details)</td>
        <td>$($item.Timestamp)</td>
    </tr>"
}

$html += @"
    </table>
    <p>Summary: 
        Healthy: $($healthData | Where-Object { $_.Status -eq 'Healthy' }).Count |
        Warning: $($healthData | Where-Object { $_.Status -eq 'Warning' }).Count |
        Critical: $($healthData | Where-Object { $_.Status -eq 'Critical' }).Count
    </p>
</body>
</html>
"@

$html | Out-File -FilePath $ReportPath
Write-Host "Report generated: $ReportPath" -ForegroundColor Green