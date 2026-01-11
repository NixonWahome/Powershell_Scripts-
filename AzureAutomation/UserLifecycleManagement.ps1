# AzureRunbook-UserLifecycle.ps1
# Runbook for automated user lifecycle management in Azure

param(
    [Parameter(Mandatory=$true)]
    [string]$Action,  # "Onboard", "Offboard", "Update"
    
    [Parameter(Mandatory=$true)]
    [string]$UserPrincipalName,
    
    [string]$ManagerUPN,
    [string]$Department,
    [switch]$TestMode
)

# Connect to Azure AD
Connect-AzAccount -Identity  # Uses Managed Identity
Connect-MgGraph -Identity

Write-Output "Starting user lifecycle automation for: $UserPrincipalName"

switch ($Action.ToLower()) {
    "onboard" {
        Write-Output "Processing onboarding for $UserPrincipalName"
        
        # 1. Create user in Azure AD
        $newUserParams = @{
            UserPrincipalName = $UserPrincipalName
            DisplayName = $UserPrincipalName.Split('@')[0]
            AccountEnabled = $true
            MailNickname = $UserPrincipalName.Split('@')[0]
            PasswordProfile = @{
                ForceChangePasswordNextSignIn = $true
                Password = [System.Web.Security.Membership]::GeneratePassword(16, 4)
            }
        }
        
        if ($ManagerUPN) {
            $manager = Get-MgUser -Filter "userPrincipalName eq '$ManagerUPN'"
            if ($manager) {
                $newUserParams.Manager = @{
                    "@odata.id" = "https://graph.microsoft.com/v1.0/users/$($manager.Id)"
                }
            }
        }
        
        if ($TestMode) {
            Write-Output "[TEST] Would create user with params:"
            $newUserParams | ConvertTo-Json | Write-Output
        } else {
            $newUser = New-MgUser @newUserParams
            Write-Output "User created: $($newUser.Id)"
            
            # 2. Assign license
            $sku = Get-MgSubscribedSku | Where-Object { $_.SkuPartNumber -eq "ENTERPRISEPACK" }
            $license = @{
                SkuId = $sku.SkuId
            }
            
            Set-MgUserLicense -UserId $newUser.Id -AddLicenses @($license) -RemoveLicenses @()
            
            # 3. Add to groups
            $groupMap = @{
                "IT" = "IT-Users-Group-ID"
                "Sales" = "Sales-Users-Group-ID"
                "HR" = "HR-Users-Group-ID"
            }
            
            if ($Department -and $groupMap.ContainsKey($Department)) {
                Add-MgGroupMember -GroupId $groupMap[$Department] -DirectoryObjectId $newUser.Id
            }
            
            # 4. Send notification
            Send-MgUserMail -UserId $newUser.Id -Message @{
                Subject = "Welcome to Company!"
                Body = @{
                    ContentType = "Text"
                    Content = "Your account has been created. Please check your email for setup instructions."
                }
                ToRecipients = @(@{
                    EmailAddress = @{
                        Address = $UserPrincipalName
                    }
                })
            }
        }
    }
    
    "offboard" {
        Write-Output "Processing offboarding for $UserPrincipalName"
        
        $user = Get-MgUser -Filter "userPrincipalName eq '$UserPrincipalName'"
        
        if ($user) {
            if ($TestMode) {
                Write-Output "[TEST] Would offboard user: $($user.UserPrincipalName)"
            } else {
                # 1. Disable account
                Update-MgUser -UserId $user.Id -AccountEnabled:$false
                
                # 2. Revoke sessions
                Revoke-MgUserSignInSession -UserId $user.Id
                
                # 3. Convert to shared mailbox
                $mailbox = Get-EXOMailbox -Identity $UserPrincipalName
                if ($mailbox) {
                    Set-Mailbox -Identity $UserPrincipalName -Type Shared
                    
                    # 4. Forward emails to manager
                    if ($ManagerUPN) {
                        Set-Mailbox -Identity $UserPrincipalName -ForwardingAddress $ManagerUPN -DeliverToMailboxAndForward $true
                    }
                }
                
                # 5. Remove licenses
                Set-MgUserLicense -UserId $user.Id -AddLicenses @() -RemoveLicenses @((Get-MgUserLicenseDetail -UserId $user.Id).SkuId)
                
                Write-Output "User offboarded successfully"
            }
        } else {
            Write-Error "User not found: $UserPrincipalName"
        }
    }
    
    "update" {
        Write-Output "Processing update for $UserPrincipalName"
        
        if ($Department) {
            $user = Get-MgUser -Filter "userPrincipalName eq '$UserPrincipalName'"
            
            if ($user -and -not $TestMode) {
                # Update department
                Update-MgUser -UserId $user.Id -Department $Department
                
                # Update group memberships
                $allGroups = @("IT-Users-Group-ID", "Sales-Users-Group-ID", "HR-Users-Group-ID")
                $targetGroup = switch ($Department) {
                    "IT" { "IT-Users-Group-ID" }
                    "Sales" { "Sales-Users-Group-ID" }
                    "HR" { "HR-Users-Group-ID" }
                }
                
                # Remove from all department groups
                foreach ($group in $allGroups) {
                    if ($group -ne $targetGroup) {
                        try {
                            Remove-MgGroupMemberByRef -GroupId $group -DirectoryObjectId $user.Id
                        } catch {
                            Write-Warning "Not a member of $group"
                        }
                    }
                }
                
                # Add to new department group
                if ($targetGroup) {
                    Add-MgGroupMember -GroupId $targetGroup -DirectoryObjectId $user.Id
                }
                
                Write-Output "User updated to department: $Department"
            }
        }
    }
    
    default {
        Write-Error "Invalid action: $Action. Use 'Onboard', 'Offboard', or 'Update'"
    }
}

Write-Output "User lifecycle automation completed"