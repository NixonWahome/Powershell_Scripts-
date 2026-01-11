<#
.SYNOPSIS
    [BRIEF DESCRIPTION - What the script does in one line]

.DESCRIPTION
    [DETAILED DESCRIPTION - What problem this script solves, how it works, and any important context]

.AUTHOR
    Nixon Wahome
    PowerShell Expert 

.VERSION
    1.0.0

.DATE
    Created:    $(Get-Date -Format "yyyy-MM-dd")
    Modified:   $(Get-Date -Format "yyyy-MM-dd")

.PARAMETER ServerName
    [Description of ServerName parameter]

.PARAMETER LogPath
    [Description of LogPath parameter]

.PARAMETER WhatIf
    Shows what would happen without making changes

.PARAMETER Confirm
    Prompts for confirmation before executing changes

.PARAMETER Verbose
    Displays detailed information during execution

.EXAMPLE
    .\ScriptTemplate.ps1 -ServerName "EXCH01"
    Basic usage example

.EXAMPLE
    .\ScriptTemplate.ps1 -ServerName "EXCH01" -LogPath "C:\Logs\output.log" -Verbose
    Advanced usage with logging and verbose output

.EXAMPLE
    .\ScriptTemplate.ps1 -ServerName "EXCH01" -WhatIf
    Test run without making changes

.NOTES
    REQUIREMENTS:
        - PowerShell 5.1 or higher
        -
    
    
    
    
    
    TESTING:
        - Last tested: $(Get-Date -Format "yyyy-MM-dd")
    
    CHANGE LOG:
        v1.0.0 - $(Get-Date -Format "yyyy-MM-dd") - Initial release by Nixon Wahome
            - [List changes]

    TAGS:
        Exchange, M365, Automation, Monitoring, Report
    
    RELATED SCRIPTS:
        - [Related script names]

.LINK
    GitHub Repository: https://github.com/NixonWahome/Powershell_Scripts-

.COMPANY
   (Example implementation based on common Exchange patterns)
    NOTE: This script is a template demonstrating best practices and may require modification
    for specific production environments.
#>

[CmdletBinding(
    SupportsShouldProcess = $true,
    ConfirmImpact = 'Medium',
    DefaultParameterSetName = 'Default'
)]
param(
    [Parameter(
        Mandatory = $true,
        Position = 0,
        HelpMessage = "Enter the target server name",
        ParameterSetName = 'Default'
    )]
    [ValidateNotNullOrEmpty()]
    [ValidatePattern("^[A-Za-z0-9\-\.]+$")]
    [Alias("Server", "ComputerName")]
    [string]$ServerName,

    [Parameter(
        Mandatory = $false,
        Position = 1,
        HelpMessage = "Specify the log file path",
        ParameterSetName = 'Default'
    )]
    [ValidateScript({
        $parent = Split-Path $_ -Parent
        if (Test-Path $parent) { $true } else { throw "Parent directory does not exist: $parent" }
    })]
    [string]$LogPath = "$env:TEMP\ScriptLog_$(Get-Date -Format 'yyyyMMdd').log",

    [Parameter(
        Mandatory = $false,
        HelpMessage = "Specify the output directory for reports"
    )]
    [string]$OutputPath = "C:\Reports",

    [Parameter(
        Mandatory = $false,
        HelpMessage = "Set the execution priority"
    )]
    [ValidateSet("Low", "Medium", "High", "Critical")]
    [string]$Priority = "Medium",

    [Parameter(
        Mandatory = $false,
        HelpMessage = "Force execution without prompts"
    )]
    [switch]$Force,

    [Parameter(
        Mandatory = $false,
        HelpMessage = "Show what would happen without making changes"
    )]
    [switch]$WhatIf,

    [Parameter(
        Mandatory = $false,
        HelpMessage = "Enable debug output"
    )]
    [switch]$DebugMode,

    [Parameter(
        Mandatory = $false,
        HelpMessage = "Specify timeout in seconds"
    )]
    [ValidateRange(30, 3600)]
    [int]$Timeout = 300
)

#region INITIALIZATION
begin {
    # Script metadata
    $ScriptName = $MyInvocation.MyCommand.Name
    $ScriptVersion = "1.0.0"
    $ExecutionStart = Get-Date
    $ExecutionId = [guid]::NewGuid().ToString()
    
    # Status tracking
    $ErrorCount = 0
    $WarningCount = 0
    $SuccessCount = 0
    
    # Performance tracking
    $PerformanceStats = [PSCustomObject]@{
        StartTime = $ExecutionStart
        EndTime = $null
        Duration = $null
        MemoryPeak = 0
    }
    
    # Output object
    $ScriptResult = [PSCustomObject]@{
        ScriptName = $ScriptName
        Version = $ScriptVersion
        ExecutionId = $ExecutionId
        StartTime = $ExecutionStart
        EndTime = $null
        Status = "Running"
        Server = $ServerName
        Results = @()
        Errors = @()
        Warnings = @()
        Summary = $null
    }

    #region FUNCTIONS
    
    function Write-ScriptLog {
        <#
        .SYNOPSIS
            Writes formatted log entries to file and console
        
        .DESCRIPTION
            Provides consistent logging with timestamp, log level, and color coding
        
        .PARAMETER Message
            The log message to write
        
        .PARAMETER Level
            Log level (INFO, WARNING, ERROR, DEBUG, SUCCESS)
        
        .PARAMETER Component
            Component or function name generating the log
        
        .EXAMPLE
            Write-ScriptLog -Message "Process started" -Level INFO -Component "Main"
        #>
        [CmdletBinding()]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Message,
            
            [Parameter(Mandatory = $false)]
            [ValidateSet("INFO", "WARNING", "ERROR", "DEBUG", "SUCCESS")]
            [string]$Level = "INFO",
            
            [Parameter(Mandatory = $false)]
            [string]$Component = "Main"
        )
        
        # Format timestamp
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
        
        # Format log entry
        $logEntry = "[$timestamp] [$ExecutionId] [$Level] [$Component] $Message"
        
        # Write to log file
        try {
            Add-Content -Path $LogPath -Value $logEntry -ErrorAction Stop
        } catch {
            # Fallback to event log if file writing fails
            Write-EventLog -LogName "Application" -Source "PowerShell" -EventId 1000 `
                -EntryType Information -Message "Failed to write to log file: $_" -ErrorAction SilentlyContinue
        }
        
        # Write to console with appropriate color
        $consoleMessage = "[$timestamp] [$Level] $Message"
        
        switch ($Level) {
            "INFO"    { Write-Host $consoleMessage -ForegroundColor White }
            "WARNING" { Write-Host $consoleMessage -ForegroundColor Yellow }
            "ERROR"   { Write-Host $consoleMessage -ForegroundColor Red }
            "DEBUG"   { if ($DebugMode) { Write-Host $consoleMessage -ForegroundColor Gray } }
            "SUCCESS" { Write-Host $consoleMessage -ForegroundColor Green }
        }
        
        # Update counters
        switch ($Level) {
            "ERROR"   { $script:ErrorCount++ }
            "WARNING" { $script:WarningCount++ }
            "SUCCESS" { $script:SuccessCount++ }
        }
    }

    function Test-Prerequisites {
        <#
        .SYNOPSIS
            Validates all prerequisites before script execution
        
        .DESCRIPTION
            Checks PowerShell version, required modules, permissions, and connectivity
        
        .RETURNS
            Boolean indicating if all prerequisites are met
        #>
        [CmdletBinding()]
        param()
        
        Write-ScriptLog -Message "Validating prerequisites..." -Level INFO -Component "Prerequisites"
        
        $prerequisites = @{
            PowerShellVersion = $false
            RequiredModules = @()
            Permissions = $false
            Connectivity = $false
        }
        
        try {
            # Check PowerShell version
            if ($PSVersionTable.PSVersion.Major -ge 5) {
                $prerequisites.PowerShellVersion = $true
                Write-ScriptLog -Message "PowerShell version $($PSVersionTable.PSVersion) supported" -Level INFO -Component "Prerequisites"
            } else {
                throw "PowerShell 5.0 or higher required. Current version: $($PSVersionTable.PSVersion)"
            }
            
            # Check required modules
            $requiredModules = @(
                @{ Name = "ActiveDirectory"; Version = "1.0.0.0" }
                # Add more modules as needed
            )
            
            foreach ($module in $requiredModules) {
                if (Get-Module -ListAvailable -Name $module.Name) {
                    $prerequisites.RequiredModules += @{
                        Name = $module.Name
                        Status = "Available"
                    }
                    Write-ScriptLog -Message "Module available: $($module.Name)" -Level INFO -Component "Prerequisites"
                } else {
                    throw "Required module not found: $($module.Name)"
                }
            }
            
            # Check permissions (example - adjust as needed)
            $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
            $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
            $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
            
            if ($isAdmin) {
                $prerequisites.Permissions = $true
                Write-ScriptLog -Message "Running with administrative privileges" -Level INFO -Component "Prerequisites"
            } else {
                Write-ScriptLog -Message "Warning: Not running as administrator" -Level WARNING -Component "Prerequisites"
            }
            
            # Check connectivity to target server
            if (Test-Connection -ComputerName $ServerName -Count 2 -Quiet) {
                $prerequisites.Connectivity = $true
                Write-ScriptLog -Message "Connectivity to $ServerName verified" -Level INFO -Component "Prerequisites"
            } else {
                throw "Cannot connect to server: $ServerName"
            }
            
            Write-ScriptLog -Message "All prerequisites validated successfully" -Level SUCCESS -Component "Prerequisites"
            return $true
            
        } catch {
            Write-ScriptLog -Message "Prerequisite check failed: $_" -Level ERROR -Component "Prerequisites"
            return $false
        }
    }

    function Invoke-SafeCommand {
        <#
        .SYNOPSIS
            Executes a command with comprehensive error handling
        
        .DESCRIPTION
            Wrapper for command execution with try/catch, logging, and retry logic
        
        .PARAMETER ScriptBlock
            The command to execute
        
        .PARAMETER CommandName
            Name of the command for logging
        
        .PARAMETER MaxRetries
            Maximum number of retry attempts
        
        .PARAMETER RetryDelay
            Delay between retries in seconds
        
        .EXAMPLE
            Invoke-SafeCommand -ScriptBlock { Get-Service "Spooler" } -CommandName "GetService"
        #>
        [CmdletBinding()]
        param(
            [Parameter(Mandatory = $true)]
            [scriptblock]$ScriptBlock,
            
            [Parameter(Mandatory = $true)]
            [string]$CommandName,
            
            [Parameter(Mandatory = $false)]
            [int]$MaxRetries = 3,
            
            [Parameter(Mandatory = $false)]
            [int]$RetryDelay = 2
        )
        
        $attempt = 0
        $lastError = $null
        
        while ($attempt -le $MaxRetries) {
            $attempt++
            
            try {
                if ($attempt -gt 1) {
                    Write-ScriptLog -Message "Retry attempt $attempt of $MaxRetries for command: $CommandName" `
                        -Level WARNING -Component "SafeCommand"
                    Start-Sleep -Seconds $RetryDelay
                }
                
                Write-ScriptLog -Message "Executing command: $CommandName (Attempt $attempt)" `
                    -Level DEBUG -Component "SafeCommand"
                
                # Execute the command
                $result = & $ScriptBlock
                
                Write-ScriptLog -Message "Command completed successfully: $CommandName" `
                    -Level DEBUG -Component "SafeCommand"
                
                return $result
                
            } catch {
                $lastError = $_
                Write-ScriptLog -Message "Command failed (Attempt $attempt): $CommandName - Error: $($_.Exception.Message)" `
                    -Level $(if ($attempt -eq $MaxRetries) { "ERROR" } else { "WARNING" }) -Component "SafeCommand"
                
                if ($attempt -eq $MaxRetries) {
                    # Add to script results
                    $script:ScriptResult.Errors += [PSCustomObject]@{
                        Timestamp = Get-Date
                        Command = $CommandName
                        Error = $lastError.Exception.Message
                        Attempts = $attempt
                    }
                    
                    throw "Command '$CommandName' failed after $MaxRetries attempts: $($lastError.Exception.Message)"
                }
            }
        }
    }

    function Export-ScriptReport {
        <#
        .SYNOPSIS
            Exports script execution results to multiple formats
        
        .DESCRIPTION
            Creates HTML, CSV, JSON, and text reports of script execution
        
        .PARAMETER ResultObject
            The script results object to export
        
        .PARAMETER OutputPath
            Directory to save reports
        
        .EXAMPLE
            Export-ScriptReport -ResultObject $ScriptResult -OutputPath "C:\Reports"
        #>
        [CmdletBinding()]
        param(
            [Parameter(Mandatory = $true)]
            [PSCustomObject]$ResultObject,
            
            [Parameter(Mandatory = $true)]
            [string]$OutputPath
        )
        
        Write-ScriptLog -Message "Exporting execution report..." -Level INFO -Component "Reporting"
        
        try {
            # Create output directory if it doesn't exist
            if (-not (Test-Path $OutputPath)) {
                New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
                Write-ScriptLog -Message "Created output directory: $OutputPath" -Level INFO -Component "Reporting"
            }
            
            $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
            $baseName = "$($ScriptName.Replace('.ps1', ''))_$($ServerName)_$timestamp"
            
            # 1. JSON Report (Full details)
            $jsonPath = Join-Path $OutputPath "$baseName.json"
            $ResultObject | ConvertTo-Json -Depth 10 | Out-File -FilePath $jsonPath -Encoding UTF8
            Write-ScriptLog -Message "JSON report saved: $jsonPath" -Level INFO -Component "Reporting"
            
            # 2. CSV Report (Tabular data)
            $csvPath = Join-Path $OutputPath "$baseName.csv"
            if ($ResultObject.Results) {
                $ResultObject.Results | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
                Write-ScriptLog -Message "CSV report saved: $csvPath" -Level INFO -Component "Reporting"
            }
            
            # 3. HTML Report (Human readable)
            $htmlPath = Join-Path $OutputPath "$baseName.html"
            $html = @"
<!DOCTYPE html>
<html>
<head>
    <title>Script Execution Report - $ScriptName</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; background-color: #f5f5f5; }
        .container { background: white; padding: 20px; border-radius: 5px; box-shadow: 0 2px 5px rgba(0,0,0,0.1); }
        h1 { color: #2c3e50; border-bottom: 2px solid #3498db; padding-bottom: 10px; }
        h2 { color: #34495e; margin-top: 20px; }
        .summary { background: #ecf0f1; padding: 15px; border-radius: 5px; margin: 20px 0; }
        .success { color: #27ae60; }
        .warning { color: #f39c12; }
        .error { color: #e74c3c; }
        table { width: 100%; border-collapse: collapse; margin: 10px 0; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #3498db; color: white; }
        tr:nth-child(even) { background-color: #f2f2f2; }
        .timestamp { color: #7f8c8d; font-size: 0.9em; }
    </style>
</head>
<body>
    <div class="container">
        <h1>📊 Script Execution Report</h1>
        <div class="timestamp">Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</div>
        
        <div class="summary">
            <h2>📈 Executive Summary</h2>
            <p><strong>Script:</strong> $($ResultObject.ScriptName) v$($ResultObject.Version)</p>
            <p><strong>Server:</strong> $($ResultObject.Server)</p>
            <p><strong>Status:</strong> <span class="$($ResultObject.Status.ToLower())">$($ResultObject.Status)</span></p>
            <p><strong>Duration:</strong> $([math]::Round($PerformanceStats.Duration.TotalMinutes, 2)) minutes</p>
            <p><strong>Results:</strong> 
                <span class="success">$SuccessCount Success</span> | 
                <span class="warning">$WarningCount Warnings</span> | 
                <span class="error">$ErrorCount Errors</span>
            </p>
        </div>
        
        <h2>📋 Detailed Results</h2>
        <table>
            <tr><th>Time</th><th>Component</th><th>Action</th><th>Status</th><th>Details</th></tr>
"@
            
            foreach ($result in $ResultObject.Results) {
                $statusClass = $result.Status.ToLower()
                $html += "<tr><td>$($result.Timestamp)</td><td>$($result.Component)</td><td>$($result.Action)</td><td class='$statusClass'>$($result.Status)</td><td>$($result.Details)</td></tr>"
            }
            
            $html += @"
        </table>
        
        <h2>⚠️ Warnings</h2>
"@
            if ($ResultObject.Warnings.Count -gt 0) {
                $html += "<ul>"
                foreach ($warning in $ResultObject.Warnings) {
                    $html += "<li><strong>$($warning.Timestamp):</strong> $($warning.Message) [$($warning.Component)]</li>"
                }
                $html += "</ul>"
            } else {
                $html += "<p>No warnings</p>"
            }
            
            $html += @"
        
        <h2>❌ Errors</h2>
"@
            if ($ResultObject.Errors.Count -gt 0) {
                $html += "<ul>"
                foreach ($error in $ResultObject.Errors) {
                    $html += "<li><strong>$($error.Timestamp):</strong> $($error.Command) - $($error.Error)</li>"
                }
                $html += "</ul>"
            } else {
                $html += "<p>No errors</p>"
            }
            
            $html += @"
        
        <h2>📊 Performance Metrics</h2>
        <p>Memory Peak: $([math]::Round($PerformanceStats.MemoryPeak / 1MB, 2)) MB</p>
        <p>Start Time: $($PerformanceStats.StartTime)</p>
        <p>End Time: $($PerformanceStats.EndTime)</p>
        
        <hr>
        <p class="timestamp">Report generated by: Nixon Wahome | Script Version: $ScriptVersion</p>
    </div>
</body>
</html>
"@
            
            $html | Out-File -FilePath $htmlPath -Encoding UTF8
            Write-ScriptLog -Message "HTML report saved: $htmlPath" -Level INFO -Component "Reporting"
            
            # 4. Text Summary
            $txtPath = Join-Path $OutputPath "$baseName.txt"
            $textReport = @"
=============================================
SCRIPT EXECUTION REPORT
=============================================
Script:      $($ResultObject.ScriptName)
Version:     $($ResultObject.Version)
Execution ID: $($ResultObject.ExecutionId)
Server:      $($ResultObject.Server)
Start Time:  $($ResultObject.StartTime)
End Time:    $($ResultObject.EndTime)
Status:      $($ResultObject.Status)
Duration:    $([math]::Round($PerformanceStats.Duration.TotalMinutes, 2)) minutes

SUMMARY:
========
Successful Operations: $SuccessCount
Warnings:             $WarningCount
Errors:               $ErrorCount

DETAILED RESULTS:
=================
$(($ResultObject.Results | Format-Table -AutoSize | Out-String).Trim())

$(if ($ResultObject.Warnings.Count -gt 0) {
"WARNINGS:
=========
$($ResultObject.Warnings | Format-Table -AutoSize | Out-String)"
})

$(if ($ResultObject.Errors.Count -gt 0) {
"ERRORS:
=======
$($ResultObject.Errors | Format-Table -AutoSize | Out-String)"
})

Generated by: Nixon Wahome
$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
=============================================
"@
            
            $textReport | Out-File -FilePath $txtPath -Encoding UTF8
            Write-ScriptLog -Message "Text report saved: $txtPath" -Level INFO -Component "Reporting"
            
            Write-ScriptLog -Message "All reports exported successfully" -Level SUCCESS -Component "Reporting"
            
        } catch {
            Write-ScriptLog -Message "Failed to export reports: $_" -Level ERROR -Component "Reporting"
        }
    }
    
    #endregion FUNCTIONS
    
    # Script Banner
    Write-Host @"
    
╔══════════════════════════════════════════════════════════╗
║                PowerShell Script Template                ║
║                     by Nixon Wahome                      ║
╚══════════════════════════════════════════════════════════╝
Script: $ScriptName
Version: $ScriptVersion
Execution ID: $ExecutionId
Start Time: $($ExecutionStart.ToString('yyyy-MM-dd HH:mm:ss'))
Target: $ServerName
Priority: $Priority

"@ -ForegroundColor Cyan
    
    # Confirm execution if not forced
    if (-not $Force) {
        $confirmationMessage = @"
You are about to execute: $ScriptName
Target Server: $ServerName
Priority Level: $Priority

This script will:
1. [Describe action 1]
2. [Describe action 2]
3. [Describe action 3]

Do you want to continue?
"@
        
        if (-not $PSCmdlet.ShouldProcess($ServerName, "Execute $ScriptName")) {
            Write-ScriptLog -Message "Execution cancelled by user" -Level WARNING -Component "Main"
            exit 0
        }
    }
    
    # Test prerequisites
    if (-not (Test-Prerequisites)) {
        Write-ScriptLog -Message "Prerequisites not met. Exiting." -Level ERROR -Component "Main"
        exit 1
    }
    
    Write-ScriptLog -Message "Script initialization completed" -Level SUCCESS -Component "Main"
}
#endregion INITIALIZATION

#region MAIN EXECUTION
process {
    Write-ScriptLog -Message "Starting main execution phase..." -Level INFO -Component "Main"
    
    try {
        # Performance monitoring
        $startMemory = (Get-Process -Id $PID).WorkingSet64
        
        #region EXAMPLE: SERVER INFORMATION COLLECTION
        Write-ScriptLog -Message "Collecting server information..." -Level INFO -Component "ServerInfo"
        
        if ($PSCmdlet.ShouldProcess($ServerName, "Collect server information")) {
            $serverInfo = Invoke-SafeCommand -ScriptBlock {
                Get-WmiObject -Class Win32_ComputerSystem -ComputerName $ServerName -ErrorAction Stop
            } -CommandName "GetServerInfo"
            
            $ScriptResult.Results += [PSCustomObject]@{
                Timestamp = Get-Date
                Component = "ServerInfo"
                Action = "Collect system information"
                Status = "Success"
                Details = "Collected data from $($serverInfo.Name)"
            }
            
            Write-ScriptLog -Message "Server name: $($serverInfo.Name)" -Level INFO -Component "ServerInfo"
            Write-ScriptLog -Message "Total memory: $([math]::Round($serverInfo.TotalPhysicalMemory/1GB, 2)) GB" -Level INFO -Component "ServerInfo"
        }
        #endregion
        
        #region EXAMPLE: SERVICE MONITORING
        Write-ScriptLog -Message "Checking critical services..." -Level INFO -Component "Services"
        
        if ($PSCmdlet.ShouldProcess($ServerName, "Monitor services")) {
            $criticalServices = @("Spooler", "W3SVC", "EventLog")
            
            foreach ($service in $criticalServices) {
                $svcInfo = Invoke-SafeCommand -ScriptBlock {
                    Get-Service -Name $service -ComputerName $ServerName -ErrorAction SilentlyContinue
                } -CommandName "GetService_$service"
                
                if ($svcInfo -and $svcInfo.Status -eq "Running") {
                    $ScriptResult.Results += [PSCustomObject]@{
                        Timestamp = Get-Date
                        Component = "Services"
                        Action = "Check $service"
                        Status = "Success"
                        Details = "Service is running"
                    }
                } else {
                    $ScriptResult.Warnings += [PSCustomObject]@{
                        Timestamp = Get-Date
                        Component = "Services"
                        Message = "Service $service is not running"
                    }
                    
                    Write-ScriptLog -Message "Service $service is not running" -Level WARNING -Component "Services"
                }
            }
        }
        #endregion
        
        #region EXAMPLE: DISK SPACE CHECK
        Write-ScriptLog -Message "Checking disk space..." -Level INFO -Component "Storage"
        
        if ($PSCmdlet.ShouldProcess($ServerName, "Check disk space")) {
            $disks = Invoke-SafeCommand -ScriptBlock {
                Get-WmiObject -Class Win32_LogicalDisk -ComputerName $ServerName -Filter "DriveType=3" -ErrorAction Stop
            } -CommandName "GetDiskInfo"
            
            foreach ($disk in $disks) {
                $freePercent = [math]::Round(($disk.FreeSpace / $disk.Size) * 100, 2)
                $freeGB = [math]::Round($disk.FreeSpace / 1GB, 2)
                
                $status = if ($freePercent -lt 10) { "Warning" } else { "Success" }
                
                $ScriptResult.Results += [PSCustomObject]@{
                    Timestamp = Get-Date
                    Component = "Storage"
                    Action = "Check disk $($disk.DeviceID)"
                    Status = $status
                    Details = "$freeGB GB free ($freePercent%)"
                }
                
                if ($freePercent -lt 10) {
                    Write-ScriptLog -Message "Low disk space on $($disk.DeviceID): $freePercent% free" -Level WARNING -Component "Storage"
                }
            }
        }
        #endregion
        
        # Update performance stats
        $currentMemory = (Get-Process -Id $PID).WorkingSet64
        $script:PerformanceStats.MemoryPeak = [math]::Max($script:PerformanceStats.MemoryPeak, $currentMemory)
        
        Write-ScriptLog -Message "Main execution completed successfully" -Level SUCCESS -Component "Main"
        
    } catch {
        Write-ScriptLog -Message "Execution failed: $_" -Level ERROR -Component "Main"
        $ScriptResult.Status = "Failed"
        throw
    }
}
#endregion MAIN EXECUTION

#region CLEANUP AND REPORTING
end {
    Write-ScriptLog -Message "Starting cleanup and reporting phase..." -Level INFO -Component "Cleanup"
    
    try {
        # Calculate execution time
        $executionEnd = Get-Date
        $executionDuration = $executionEnd - $ExecutionStart
        
        # Update performance stats
        $script:PerformanceStats.EndTime = $executionEnd
        $script:PerformanceStats.Duration = $executionDuration
        
        # Update script result
        $script:ScriptResult.EndTime = $executionEnd
        $script:ScriptResult.Status = if ($ErrorCount -eq 0) { "Success" } else { "CompletedWithErrors" }
        $script:ScriptResult.Summary = [PSCustomObject]@{
            TotalOperations = $SuccessCount + $WarningCount + $ErrorCount
            Successful = $SuccessCount
            Warnings = $WarningCount
            Errors = $ErrorCount
            SuccessRate = if (($SuccessCount + $WarningCount + $ErrorCount) -gt 0) {
                [math]::Round(($SuccessCount / ($SuccessCount + $WarningCount + $ErrorCount)) * 100, 2)
            } else { 0 }
        }
        
        # Export reports
        Export-ScriptReport -ResultObject $ScriptResult -OutputPath $OutputPath
        
        # Display summary
        Write-Host @"
        
╔══════════════════════════════════════════════════════════╗
║                    EXECUTION SUMMARY                     ║
╚══════════════════════════════════════════════════════════╝
Script:         $ScriptName
Version:        $ScriptVersion
Execution ID:   $ExecutionId
Target Server:  $ServerName
Status:         $($ScriptResult.Status)
Duration:       $([math]::Round($executionDuration.TotalMinutes, 2)) minutes
Start Time:     $($ExecutionStart.ToString('HH:mm:ss'))
End Time:       $($executionEnd.ToString('HH:mm:ss'))

RESULTS:
--------
✅ Successful:  $SuccessCount
⚠️  Warnings:   $WarningCount
❌ Errors:      $ErrorCount
📈 Success Rate: $($ScriptResult.Summary.SuccessRate)%

Reports saved to: $OutputPath
Log file:        $LogPath

"@ -ForegroundColor $(if ($ErrorCount -eq 0) { "Green" } else { "Yellow" })
        
        Write-ScriptLog -Message "Script execution completed. Status: $($ScriptResult.Status)" -Level SUCCESS -Component "Cleanup"
        
        # Return result object if needed for pipeline
        if ($PSCmdlet.MyInvocation.PipelineLength -eq 1 -and $PSCmdlet.MyInvocation.PipelinePosition -eq 1) {
            return $ScriptResult
        }
        
    } catch {
        Write-ScriptLog -Message "Cleanup failed: $_" -Level ERROR -Component "Cleanup"
        exit 1
    } finally {
        # Always executed - cleanup resources
        Write-ScriptLog -Message "Script cleanup completed" -Level INFO -Component "Cleanup"
        
        # Exit with appropriate code
        if ($ErrorCount -eq 0) {
            exit 0
        } else {
            exit 1
        }
    }
}
#endregion CLEANUP AND REPORTING