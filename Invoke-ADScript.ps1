<#
.SYNOPSIS
    1. Gets targets (either from AD or a text file).
    2. Pings them using Multi-threading (Speed).
    3. Runs the script on only the live ones.
    
.EXAMPLE
    .\Script.ps1 -ScriptPath ".\audit.ps1" -AllComputers
    Runs against all AD computers active in the last 60 days.

.EXAMPLE
    .\Script.ps1 -ScriptPath ".\audit.ps1" -Computers "C:\servers.txt"
    Runs against the list of names inside servers.txt.
#>
[CmdletBinding(DefaultParameterSetName = "ADSource")]
param (
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidateScript({ Test-Path $_ -PathType Leaf })]
    [string]$ScriptPath,

    # --- Mode Selection ---
    [Parameter(ParameterSetName = "ADSource", Mandatory = $false)]
    [switch]$AllComputers,

    [Parameter(Mandatory = $false)]
    [switch]$IncludeServers,

    [Parameter(ParameterSetName = "FileSource", Mandatory = $false)]
    [ValidateScript({ Test-Path $_ -PathType Leaf })]
    [string]$Computers, # Path to text file containing computer names

    [Parameter(Mandatory=$false)]
    [string]$Computer,
    # ----------------------

    [switch]$ResolveEmails,
    [int]$MaxDaysInactive = 60,
    [int]$TimeoutMS = 2000, # Ping timeout
    [string]$OutputCsvPath = ".\InvokeReport.csv"
)

function Get-ADEmail {
    param([string]$FullUserName)
    if ([string]::IsNullOrWhiteSpace($FullUserName) -or $FullUserName -match "Unknown") { return $null }
    try {
        $samAccountName = $FullUserName.Split('\')[-1]
        $searcher = [adsisearcher]"(&(objectCategory=person)(objectClass=user)(sAMAccountName=$samAccountName))"
        $searcher.ClientTimeout = "00:00:15"
        $result = $searcher.FindOne()
        if ($result -and $result.Properties.Contains("mail")) {
            return $result.Properties["mail"][0]
        }
    }
    catch { }
    return $null
}

# ==========================================
# STAGE 1: TARGET ACQUISITION
# ==========================================
$PotentialTargets = @()

if ($PSCmdlet.ParameterSetName -eq "FileSource") {
    # --- FILE MODE ---
    Write-Host "1. Reading targets from file: $Computers..." -ForegroundColor Cyan
    try {
        # Reads file, removes empty lines, trims whitespace
        $PotentialTargets = Get-Content -Path $Computers | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim() }
    }
    catch {
        Write-Error "Failed to read computer list file."; return
    }
}
elseif ($PSCmdlet.ParameterSetName -eq "ADSource" -and $AllComputers) {
    # --- AD MODE (Default) ---
    $CutoffDate = (Get-Date).AddDays(-$MaxDaysInactive)
    

    try {
        # Get computers active within the last X days
        if ($IncludeServers) {
            Write-Host "1. Fetching computers active since $($CutoffDate.ToShortDateString())... Including Servers..." -ForegroundColor Cyan
            $PotentialTargets = Get-ADComputer -Filter "Enabled -eq 'True' -and OperatingSystem -like '*Windows*' -and PasswordLastSet -gt '$CutoffDate'" -Properties PasswordLastSet -ErrorAction Stop | 
            Select-Object -ExpandProperty Name
        }
        else {
            Write-Host "1. Fetching computers active since $($CutoffDate.ToShortDateString())... Not Including Servers..." -ForegroundColor Cyan
            # REQUIRED: Set this to the OU Distinguished Name you want to exclude when servers are not included.
            # Example: OU=Servers,OU=Computer Objects,DC=contoso,DC=com
            $IgnoreOU = "<SET_ME: OU=Servers,OU=Computer Objects,DC=contoso,DC=com>"
            if ($IgnoreOU -like "<SET_ME:*") {
                Write-Error "Edit Invoke-ADScript.ps1 and set `$IgnoreOU in Stage 1 before running -AllComputers without -IncludeServers."
                return
            }
            $PotentialTargets = Get-ADComputer -Filter "Enabled -eq 'True' -and OperatingSystem -like '*Windows*' -and PasswordLastSet -gt '$CutoffDate'" -Properties PasswordLastSet -ErrorAction Stop | 
            Where-Object { $_.DistinguishedName -notlike "*$IgnoreOU" } |
            Select-Object -ExpandProperty Name
        }
    }
    catch {
        Write-Error "AD Query Failed. Ensure RSAT is installed and you have permission."; return
    }
}
elseif ($Computer){
    $PotentialTargets = $Computer
}
else {
    Write-Error "No valid target source specified. Use -AllComputers or -Computers <path>."; return
}

$TotalCount = $PotentialTargets.Count
if ($TotalCount -eq 0) { Write-Warning "No targets found in source."; return }
Write-Host "   > Target List: $TotalCount computers." -ForegroundColor Cyan

# ==========================================
# STAGE 2: HIGH-SPEED PARALLEL PING
# ==========================================
Write-Host "2. Verifying connectivity..." -ForegroundColor Cyan

$LiveTargets = [System.Collections.Generic.List[string]]::new()
$Offline = [System.Collections.Generic.List[string]]::new()

# Create a thread pool (RunspacePool)
$RunspacePool = [runspacefactory]::CreateRunspacePool(1, 100)
$RunspacePool.Open()
$Jobs = @()

foreach ($Computer in $PotentialTargets) {
    # This block runs in the background for each computer
    $Job = [powershell]::Create().AddScript({
            param($Target, $Timeout)
            try {
                $Ping = [System.Net.NetworkInformation.Ping]::new()
                $Reply = $Ping.Send($Target, $Timeout)
                if ($Reply.Status -eq 'Success') { return $Target }
            }
            catch {}
            return $null
        }).AddArgument($Computer).AddArgument($TimeoutMS)
    
    $Job.RunspacePool = $RunspacePool
    
    $Jobs += [PSCustomObject]@{
        Pipe   = $Job
        Result = $Job.BeginInvoke()
    }
}

# Wait for pings to finish (with progress bar)
$JobCount = $Jobs.Count
while (($Jobs | Where-Object { $_.Result.IsCompleted }).Count -lt $JobCount) {
    $Done = ($Jobs | Where-Object { $_.Result.IsCompleted }).Count
    # Prevent divide by zero if list is empty
    if ($JobCount -gt 0) {
        Write-Progress -Activity "Pinging Computers" -Status "$Done / $JobCount completed" -PercentComplete (($Done / $JobCount) * 100)
    }
    Start-Sleep -Milliseconds 100
}
Write-Progress -Activity "Pinging Computers" -Completed

# Collect Results
foreach ($Job in $Jobs) {
    $Outcome = $Job.Pipe.EndInvoke($Job.Result)
    $Job.Pipe.Dispose()
    
    if ($Outcome) { $LiveTargets.Add($Outcome) }
    else { $Offline.Add("Offline") } # Just counting
}
$RunspacePool.Close()

Write-Host "   > Online:  $($LiveTargets.Count)" -ForegroundColor Green
Write-Host "   > Offline: $($Offline.Count) (Skipped)" -ForegroundColor DarkGray

if ($LiveTargets.Count -eq 0) { Write-Warning "No computers are online right now."; return }

# ==========================================
# STAGE 3: EXECUTION
# ==========================================
Write-Host "3. Deploying script to $($LiveTargets.Count) machines..." -ForegroundColor Cyan

# We give Invoke-Command a longer timeout than the ping
$SessionOptions = New-PSSessionOption -OpenTimeout $TimeoutMS -CancelTimeout $TimeoutMS -NoMachineProfile

$Results = Invoke-Command -ComputerName $LiveTargets -FilePath $ScriptPath -SessionOption $SessionOptions -ErrorAction SilentlyContinue -ErrorVariable ConnectErrors

# ==========================================
# STAGE 4: EXPORT
# ==========================================
if ($Results) {
    Write-Host "Processing results..." -ForegroundColor Yellow
    
    $FinalReport = [System.Collections.Generic.List[PSObject]]::new()

    foreach ($Row in $Results) {
        # Create a clean copy without the PowerShell remoting metadata
        $NewRow = $Row | Select-Object * -ExcludeProperty PSShowComputerName, RunspaceId, PSComputerName

        if ($null -eq $NewRow){
            continue
        }

        # --- DYNAMIC EMAIL LOGIC ---
        if ($ResolveEmails) {
            # Check if this row actually HAS a user property
            $UserProp = $null
            if ($NewRow.PSObject.Properties["User"]) { $UserProp = "User" }
            elseif ($NewRow.PSObject.Properties["UserName"]) { $UserProp = "UserName" }
            elseif ($NewRow.PSObject.Properties["Username"]) { $UserProp = "Username" }

            if ($UserProp) {
                $EmailAddress = Get-ADEmail -FullUserName $NewRow.$UserProp
                $NewRow | Add-Member -MemberType NoteProperty -Name "UserEmail" -Value $EmailAddress -Force
            }
        }
        # ---------------------------

        $FinalReport.Add($NewRow)
    }

    $FinalReport | Export-Csv -Path $OutputCsvPath -NoTypeInformation -Force
    Write-Host "Done! Report: $OutputCsvPath" -ForegroundColor Green
}
else {
    Write-Warning "No data returned from the active machines."
}

# ==========================================
# STAGE 5: EXPORT ERRORS
# ==========================================
if ($ConnectErrors) {
    Write-Host "`n! $($ConnectErrors.Count) connections failed during execution." -ForegroundColor Red
    
    # Create a filename for errors: "Report.csv" -> "Report_Errors.csv"
    $ErrorCsvPath = $OutputCsvPath.Replace(".csv", "_Errors.csv")
    if ($ErrorCsvPath -eq $OutputCsvPath) { $ErrorCsvPath = $OutputCsvPath + ".Errors.csv" }

    # Extract clean info from the error objects
    $ConnectErrors | Select-Object @{N = 'ComputerName'; E = { $_.TargetObject } }, @{N = 'ErrorMessage'; E = { $_.Exception.Message } }, @{N = 'Category'; E = { $_.CategoryInfo.Reason } } | 
    Export-Csv -Path $ErrorCsvPath -NoTypeInformation -Force
    
    Write-Host "Error Log Saved: $ErrorCsvPath" -ForegroundColor Red
}
