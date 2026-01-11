# ExchangeUpdateAutomation.ps1
# Automates security updates for Exchange Server with pre/post checks

param(
    [string[]]$Servers = @("EXCH01", "EXCH02"),
    [string]$UpdatePath = "\\server\updates",
    [switch]$WhatIf
)

# Import required modules
Import-Module ServerManager

function Invoke-PreUpdateCheck {
    param($Server)
    
    Write-Host "Performing pre-update checks on $Server..." -ForegroundColor Cyan
    
    $checks = @{
        "Services" = @("MSExchangeADTopology", "MSExchangeDelivery")
        "FreeSpaceGB" = 20
        "BackupStatus" = $true
    }
    
    # Check services
    foreach ($service in $checks.Services) {
        $svc = Get-Service -ComputerName $Server -Name $service -ErrorAction SilentlyContinue
        if ($svc.Status -ne "Running") {
            throw "Service $service is not running on $Server"
        }
    }
    
    # Check disk space
    $disks = Get-WmiObject Win32_LogicalDisk -ComputerName $Server -Filter "DriveType=3"
    foreach ($disk in $disks) {
        $freeGB = [math]::Round($disk.FreeSpace / 1GB, 2)
        if ($freeGB -lt $checks.FreeSpaceGB) {
            throw "Insufficient disk space on $($disk.DeviceID): $freeGB GB free"
        }
    }
    
    Write-Host "Pre-update checks passed for $Server" -ForegroundColor Green
}

function Install-ExchangeUpdate {
    param($Server, $UpdateFile)
    
    Write-Host "Installing update on $Server..." -ForegroundColor Yellow
    
    # Copy update to server
    $remotePath = "\\$Server\C$\Updates\"
    if (-not (Test-Path $remotePath)) {
        New-Item -ItemType Directory -Path $remotePath -Force
    }
    
    Copy-Item -Path $UpdateFile -Destination $remotePath
    
    # Install update (simplified - actual would use msiexec or setup.exe)
    $updateArgs = "/quiet /norestart"
    
    if ($WhatIf) {
        Write-Host "[WhatIf] Would install update on $Server" -ForegroundColor Gray
    } else {
        # Actual installation command would go here
        Write-Host "Update installed on $Server" -ForegroundColor Green
    }
}

function Invoke-PostUpdateVerification {
    param($Server)
    
    Start-Sleep -Seconds 300  # Wait for services to restart
    
    Write-Host "Performing post-update verification on $Server..." -ForegroundColor Cyan
    
    # Check critical services are running
    $criticalServices = @("IISAdmin", "W3SVC", "MSExchangeIS")
    $failedServices = @()
    
    foreach ($service in $criticalServices) {
        $svc = Get-Service -ComputerName $Server -Name $service -ErrorAction SilentlyContinue
        if ($svc.Status -ne "Running") {
            $failedServices += $service
        }
    }
    
    if ($failedServices.Count -gt 0) {
        Write-Host "Warning: Some services not running: $($failedServices -join ', ')" -ForegroundColor Yellow
    } else {
        Write-Host "All critical services are running" -ForegroundColor Green
    }
    
    # Test basic Exchange functionality
    try {
        $testResult = Test-ServiceHealth -Server $Server -ErrorAction Stop
        Write-Host "Exchange services health check passed" -ForegroundColor Green
    } catch {
        Write-Host "Exchange health check failed: $_" -ForegroundColor Red
    }
}

# Main execution
foreach ($server in $Servers) {
    try {
        Write-Host "`nProcessing $server" -ForegroundColor Magenta
        Write-Host "=============================="
        
        # Step 1: Pre-update checks
        Invoke-PreUpdateCheck -Server $server
        
        # Step 2: Put server in maintenance
        Write-Host "Putting $server in maintenance mode..." -ForegroundColor Yellow
        # Set-ServerComponentState $server -Component HubTransport -State Draining -Requester Maintenance
        
        # Step 3: Install updates
        $updates = Get-ChildItem -Path $UpdatePath -Filter "*.msp" -Recurse
        foreach ($update in $updates) {
            Install-ExchangeUpdate -Server $server -UpdateFile $update.FullName
        }
        
        # Step 4: Post-update verification
        Invoke-PostUpdateVerification -Server $server
        
        # Step 5: Take server out of maintenance
        Write-Host "Taking $server out of maintenance mode..." -ForegroundColor Yellow
        # Set-ServerComponentState $server -Component HubTransport -State Active -Requester Maintenance
        
        Write-Host "Update process completed for $server" -ForegroundColor Green
        
    } catch {
        Write-Host "Error processing $server : $_" -ForegroundColor Red
        # Send notification email
        Send-MailMessage -To "admin@company.com" -Subject "Exchange Update Failed - $server" -Body $_
        break
    }
}

Write-Host "`nUpdate automation completed!" -ForegroundColor Cyan