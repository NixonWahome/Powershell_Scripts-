
# M365SecurityReport.ps1
# Comprehensive security reporting for Microsoft 365

param(
    [string]$OutputPath = "C:\Reports\M365Security_$(Get-Date -Format 'yyyyMMdd').csv",
    [switch]$SendEmail
)

# Connect to required services
Connect-MgGraph -Scopes "AuditLog.Read.All", "User.Read.All", "Reports.Read.All"
Connect-ExchangeOnline -ShowBanner:$false

function Get-MFAStatusReport {
    $users = Get-MsolUser -All
    $mfaReport = @()
    
    foreach ($user in $users) {
        $mfaEnabled = ($user.StrongAuthenticationMethods | Where-Object { $_.IsDefault -eq $true }).Count -gt 0
        
        $mfaReport += [PSCustomObject]@{
            UserPrincipalName = $user.UserPrincipalName
            DisplayName = $user.DisplayName
            Department = $user.Department
            MFAEnabled = $mfaEnabled
            AccountEnabled = $user.AccountEnabled
            LastPasswordChange = $user.LastPasswordChangeTimestamp
            RiskLevel = "Low"  # Simplified - would use Identity Protection API
        }
    }
    
    return $mfaReport
}

function Get-MailboxAuditReport {
    $auditReport = @()
    
    # Get mailbox audit configuration
    $mailboxes = Get-Mailbox -ResultSize Unlimited
    
    foreach ($mbx in $mailboxes) {
        $auditConfig = Get-MailboxAudit -Identity $mbx.Identity
        
        $auditReport += [PSCustomObject]@{
            Mailbox = $mbx.UserPrincipalName
            AuditEnabled = $auditConfig.AuditEnabled
            AuditLogAgeLimit = $auditConfig.AuditLogAgeLimit
            LastAuditRecord = (Get-MailboxAuditLog -Identity $mbx.Identity -StartDate (Get-Date).AddDays(-7) -EndDate (Get-Date)).Count
            ForwardingEnabled = [bool]$mbx.ForwardingAddress
            InactiveDays = ((Get-Date) - $mbx.LastLogonTime).Days
        }
    }
    
    return $auditReport
}

function Get-SignInActivity {
    # Requires Azure AD Premium P1/P2
    $signIns = Get-MgAuditLogSignIn -Top 1000
    
    $activityReport = $signIns | ForEach-Object {
        [PSCustomObject]@{
            Timestamp = $_.CreatedDateTime
            UserPrincipalName = $_.UserPrincipalName
            AppDisplayName = $_.AppDisplayName
            IPAddress = $_.IPAddress
            Location = $_.Location.City + ", " + $_.Location.State
            Status = $_.Status.ErrorCode
            RiskLevel = $_.RiskDetail
            Device = $_.DeviceDetail.DisplayName
        }
    }
    
    return $activityReport
}

function Get-SharingReport {
    $sharingReport = @()
    
    # Get external sharing for SharePoint sites
    $sites = Get-MgSite -All
    
    foreach ($site in $sites) {
        $externalUsers = Get-MgSitePermission -SiteId $site.Id | 
                        Where-Object { $_.GrantedTo.User.Email -notlike "*@company.com" }
        
        if ($externalUsers) {
            $sharingReport += [PSCustomObject]@{
                SiteUrl = $site.WebUrl
                ExternalUsersCount = $externalUsers.Count
                PermissionLevel = ($externalUsers.Roles -join ', ')
                LastModified = $site.LastModifiedDateTime
            }
        }
    }
    
    return $sharingReport
}

# Generate reports
Write-Host "Collecting M365 Security Data..." -ForegroundColor Cyan

$mfaReport = Get-MFAStatusReport
$mailboxReport = Get-MailboxAuditReport
$activityReport = Get-SignInActivity
$sharingReport = Get-SharingReport

# Create summary
$summary = [PSCustomObject]@{
    ReportDate = Get-Date
    TotalUsers = $mfaReport.Count
    MFAEnabled = ($mfaReport | Where-Object { $_.MFAEnabled -eq $true }).Count
    MFACompliance = [math]::Round((($mfaReport | Where-Object { $_.MFAEnabled -eq $true }).Count / $mfaReport.Count) * 100, 2)
    MailboxesAudited = ($mailboxReport | Where-Object { $_.AuditEnabled -eq $true }).Count
    ExternalShares = $sharingReport.Count
    RiskySignIns = ($activityReport | Where-Object { $_.RiskLevel -ne "none" }).Count
}

# Export to CSV
$combinedReport = @()
$mfaReport | ForEach-Object { 
    $combinedReport += [PSCustomObject]@{
        ReportType = "MFA Status"
        Data = ($_ | ConvertTo-Json -Compress)
        Timestamp = Get-Date
    }
}

$combinedReport | Export-Csv -Path $OutputPath -NoTypeInformation

Write-Host "`nSecurity Report Summary:" -ForegroundColor Green
$summary | Format-List

if ($SendEmail) {
    # Send report to security team
    Send-MailMessage `
        -To "security@company.com" `
        -Subject "M365 Security Report - $(Get-Date -Format 'yyyy-MM-dd')" `
        -Body ($summary | Format-List | Out-String) `
        -Attachments $OutputPath `
        -From "security-reports@company.com" `
        -SmtpServer "smtp.office365.com"
    
    Write-Host "Report sent via email" -ForegroundColor Green
}

Write-Host "`nReport saved to: $OutputPath" -ForegroundColor Cyan