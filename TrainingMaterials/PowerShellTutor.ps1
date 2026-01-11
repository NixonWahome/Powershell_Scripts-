# PowerShellTutor.ps1
# Interactive PowerShell learning module for team training

function Show-PowerShellMenu {
    Clear-Host
    Write-Host @"
╔═══════════════════════════════════════╗
║    PowerShell Interactive Tutor       ║
╠═══════════════════════════════════════╣
║ 1. Learn Basic Commands               ║
║ 2. Practice Variables                 ║
║ 3. Understand Loops                   ║
║ 4. Work with Functions                ║
║ 5. Explore PowerShell Modules         ║
║ 6. Real-world Scenarios               ║
║ 7. Exit                               ║
╚═══════════════════════════════════════╝
"@ -ForegroundColor Cyan
    
    $choice = Read-Host "`nSelect an option (1-7)"
    return $choice
}

function Learn-BasicCommands {
    Clear-Host
    Write-Host "📚 Basic PowerShell Commands" -ForegroundColor Green
    Write-Host "=============================`n"
    
    $commands = @{
        "Get-Process" = "Lists all running processes"
        "Get-Service" = "Shows all Windows services"
        "Get-ChildItem" = "Lists files and folders (like 'dir' or 'ls')"
        "Get-Help" = "Shows help for any command"
        "Set-Location" = "Changes directory (like 'cd')"
        "Copy-Item" = "Copies files or folders"
        "Remove-Item" = "Deletes files or folders"
    }
    
    foreach ($cmd in $commands.Keys) {
        Write-Host "• $cmd" -ForegroundColor Yellow
        Write-Host "  $($commands[$cmd])`n"
    }
    
    Write-Host "`nTry these commands:" -ForegroundColor Cyan
    Write-Host "1. Get-Process | Where-Object { `$_.CPU -gt 100 }"
    Write-Host "2. Get-Service | Where-Object { `$_.Status -eq 'Stopped' }"
    Write-Host "3. Get-ChildItem -Path C:\ -Filter *.txt -Recurse"
    
    $try = Read-Host "`nWant to try a command? (Y/N)"
    if ($try -eq 'Y') {
        $command = Read-Host "Enter command to try"
        try {
            Invoke-Expression $command
        } catch {
            Write-Host "Error: $_" -ForegroundColor Red
        }
    }
    
    Pause
}

function Practice-Variables {
    Clear-Host
    Write-Host "🔤 PowerShell Variables" -ForegroundColor Green
    Write-Host "=======================`n"
    
    Write-Host "Variable Types:" -ForegroundColor Yellow
    Write-Host @"
• `$variable = "value"           # String
• `$number = 42                  # Integer
• `$array = @(1, 2, 3)           # Array
• `$hashtable = @{Key="Value"}   # Hashtable
• `$object = [PSCustomObject]@{  # Custom Object
    Name = "John"
    Age = 30
}
"@
    
    Write-Host "`nExample Exercise:" -ForegroundColor Cyan
    Write-Host @"
# Create a user object
`$user = [PSCustomObject]@{
    Username = "jsmith"
    FullName = "John Smith"
    Department = "IT"
    IsActive = `$true
}

# Display the user
`$user

# Access properties
`$user.Department
`$user.FullName
"@
    
    $try = Read-Host "`nTry creating a variable? (Y/N)"
    if ($try -eq 'Y') {
        $varName = Read-Host "Enter variable name (without $)"
        $varValue = Read-Host "Enter value"
        Invoke-Expression "`$$varName = '$varValue'"
        Write-Host "Variable created: `$$varName = $(Get-Variable $varName -ValueOnly)" -ForegroundColor Green
    }
    
    Pause
}

function RealWorld-Scenarios {
    Clear-Host
    Write-Host "💼 Real-World PowerShell Scenarios" -ForegroundColor Green
    Write-Host "==================================`n"
    
    Write-Host "Scenario 1: User Account Report" -ForegroundColor Yellow
    Write-Host @"
# Generate a report of all users in specific department
function Get-UserReport {
    param([string]`$Department)
    
    `$users = Get-ADUser -Filter * -Properties Department, LastLogonDate
    `$filteredUsers = `$users | Where-Object { `$_.Department -eq `$Department }
    
    `$report = `$filteredUsers | Select-Object Name, 
        SamAccountName, 
        Department,
        @{Name='LastLogon';Expression={`$_.LastLogonDate.ToString('yyyy-MM-dd')}},
        @{Name='InactiveDays';Expression={((Get-Date) - `$_.LastLogonDate).Days}}
    
    `$report | Export-Csv -Path "C:\Reports\`$Department-Users.csv" -NoTypeInformation
    return `$report
}

# Usage:
# Get-UserReport -Department "IT"
"@
    
    Write-Host "`nScenario 2: Service Monitor" -ForegroundColor Yellow
    Write-Host @"
# Monitor critical services and restart if stopped
function Monitor-Services {
    param([string[]]`$Services)
    
    foreach (`$service in `$Services) {
        `$svc = Get-Service -Name `$service
        
        if (`$svc.Status -ne 'Running') {
            Write-Host "`$service is stopped. Attempting to restart..." -ForegroundColor Yellow
            try {
                Start-Service -Name `$service
                Write-Host "`$service restarted successfully" -ForegroundColor Green
                
                # Send notification
                Send-MailMessage -To "admin@company.com" `
                    -Subject "Service Restarted: `$service" `
                    -Body "The `$service was stopped and has been restarted." `
                    -From "monitor@company.com"
            } catch {
                Write-Host "Failed to restart `$service : `$_" -ForegroundColor Red
            }
        }
    }
}

# Usage:
# Monitor-Services -Services @("W3SVC", "SQLSERVERAGENT", "Spooler")
"@
    
    Pause
}

# Main interactive loop
do {
    $choice = Show-PowerShellMenu
    
    switch ($choice) {
        "1" { Learn-BasicCommands }
        "2" { Practice-Variables }
        "3" { Write-Host "Loops module - Coming soon!"; Pause }
        "4" { Write-Host "Functions module - Coming soon!"; Pause }
        "5" { Write-Host "Modules module - Coming soon!"; Pause }
        "6" { RealWorld-Scenarios }
        "7" { Write-Host "Happy scripting! Goodbye!" -ForegroundColor Green; break }
        default { Write-Host "Invalid choice" -ForegroundColor Red; Pause }
    }
} while ($choice -ne "7")