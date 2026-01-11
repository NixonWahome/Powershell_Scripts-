# M365UserProvisioning.ps1
# Automated user provisioning with license assignment and group membership

param(
    [Parameter(Mandatory=$true)]
    [string]$CsvPath,
    
    [string]$Department,
    [switch]$WhatIf
)

# Connect to Microsoft 365
function Connect-M365 {
    try {
        # Check for existing connection
        if (-not (Get-MgContext)) {
            Connect-MgGraph -Scopes "User.ReadWrite.All", "Group.ReadWrite.All", "Directory.ReadWrite.All"
        }
        Connect-ExchangeOnline -ShowBanner:$false
        Write-Host "Connected to Microsoft 365" -ForegroundColor Green
    } catch {
        throw "Failed to connect to Microsoft 365: $_"
    }
}

function New-M365User {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [PSCustomObject]$UserData,
        
        [string]$DefaultPassword = "TempP@ssw0rd!",
        [switch]$WhatIf
    )
    
    $userParams = @{
        UserPrincipalName = $UserData.Email
        DisplayName = "$($UserData.FirstName) $($UserData.LastName)"
        GivenName = $UserData.FirstName
        Surname = $UserData.LastName
        MailNickname = $UserData.Email.Split('@')[0]
        AccountEnabled = $true
        PasswordProfile = @{
            ForceChangePasswordNextSignIn = $true
            Password = $DefaultPassword
        }
        Department = $UserData.Department
        JobTitle = $UserData.JobTitle
        UsageLocation = $UserData.Country
    }
    
    Write-Host "Creating user: $($UserData.Email)" -ForegroundColor Cyan
    
    if ($WhatIf) {
        Write-Host "[WhatIf] Would create user with parameters:" -ForegroundColor Gray
        $userParams | ConvertTo-Json | Write-Host
        return $null
    } else {
        $newUser = New-MgUser @userParams
        Write-Host "User created: $($newUser.UserPrincipalName)" -ForegroundColor Green
        return $newUser
    }
}

function Set-UserLicense {
    param(
        [Parameter(Mandatory=$true)]
        [string]$UserPrincipalName,
        
        [Parameter(Mandatory=$true)]
        [string]$LicenseSkuId,
        
        [switch]$WhatIf
    )
    
    # Map department to license (simplified)
    $licenseMap = @{
        "IT" = "Company:ENTERPRISEPACK"
        "Sales" = "Company:STANDARDPACK"
        "HR" = "Company:STANDARDPACK"
        "Default" = "Company:EXCHANGESTANDARD"
    }
    
    if ($WhatIf) {
        Write-Host "[WhatIf] Would assign license to $UserPrincipalName" -ForegroundColor Gray
        return
    }
    
    try {
        Set-MsolUserLicense -UserPrincipalName $UserPrincipalName -AddLicenses $LicenseSkuId
        Write-Host "License assigned to $UserPrincipalName" -ForegroundColor Green
    } catch {
        Write-Host "Failed to assign license: $_" -ForegroundColor Red
    }
}

function Add-UserToGroups {
    param(
        [Parameter(Mandatory=$true)]
        [string]$UserPrincipalName,
        
        [string[]]$Groups,
        
        [switch]$WhatIf
    )
    
    foreach ($group in $Groups) {
        if ($WhatIf) {
            Write-Host "[WhatIf] Would add $UserPrincipalName to $group" -ForegroundColor Gray
        } else {
            try {
                Add-DistributionGroupMember -Identity $group -Member $UserPrincipalName -Confirm:$false
                Write-Host "Added to $group" -ForegroundColor Green
            } catch {
                Write-Host "Failed to add to $group : $_" -ForegroundColor Yellow
            }
        }
    }
}

function Send-WelcomeEmail {
    param(
        [Parameter(Mandatory=$true)]
        [string]$UserPrincipalName,
        
        [PSCustomObject]$UserData
    )
    
    $welcomeTemplate = @"
Dear $($UserData.FirstName),

Welcome to Company! Your account has been created.

Account Details:
- Email: $($UserData.Email)
- Temporary Password: [See separate secure message]
- Please change your password on first login

Resources:
- Company Portal: https://portal.company.com
- IT Help Desk: support@company.com

Best regards,
IT Team
"@
    
    Send-MailMessage `
        -To $UserData.Email `
        -Subject "Welcome to Company!" `
        -Body $welcomeTemplate `
        -From "it@company.com" `
        -SmtpServer "smtp.office365.com"
}

# Main execution
try {
    # Connect to M365
    Connect-M365
    
    # Import user data
    $users = Import-Csv -Path $CsvPath
    
    foreach ($user in $users) {
        Write-Host "`nProcessing: $($user.Email)" -ForegroundColor Magenta
        Write-Host "------------------------------"
        
        # Create user
        $newUser = New-M365User -UserData $user -WhatIf:$WhatIf
        
        if ($newUser -and -not $WhatIf) {
            # Assign license
            Set-UserLicense -UserPrincipalName $user.Email -LicenseSkuId "Company:ENTERPRISEPACK" -WhatIf:$WhatIf
            
            # Add to groups based on department
            $groups = switch ($user.Department) {
                "IT" { @("IT-Department", "All-Employees") }
                "Sales" { @("Sales-Team", "All-Employees") }
                default { @("All-Employees") }
            }
            
            Add-UserToGroups -UserPrincipalName $user.Email -Groups $groups -WhatIf:$WhatIf
            
            # Send welcome email
            Send-WelcomeEmail -UserPrincipalName $user.Email -UserData $user
            
            Write-Host "User provisioning completed for $($user.Email)" -ForegroundColor Green
        }
    }
    
    Write-Host "`nProvisioning completed!" -ForegroundColor Cyan
    
} catch {
    Write-Host "Error: $_" -ForegroundColor Red
} finally {
    # Disconnect sessions
    Disconnect-ExchangeOnline -Confirm:$false
    Disconnect-MgGraph
}