# --- Target User Detection ---
$LoggedOnUser = $null
$UserSID = $null
$ErrorStatus = "None"

try {
    # Attempt to find the user currently at the physical/virtual console
    $LoggedOnUser = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).UserName
    
    if ($null -ne $LoggedOnUser) {
        $UserSID = (New-Object System.Security.Principal.NTAccount($LoggedOnUser)).Translate([System.Security.Principal.SecurityIdentifier]).Value
        $RegPath = "Registry::HKEY_USERS\$UserSID\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize"
    } else {
        $ErrorStatus = "No user currently logged into console"
    }
} catch {
    $ErrorStatus = "Error detecting user: $($_.Exception.Message)"
}

# --- Drive Detection ---
$InternalDisks = Get-PhysicalDisk | Where-Object { $_.BusType -ne "USB" }
$MediaTypes = ($InternalDisks.MediaType | Select-Object -Unique) -join ", "
$BusTypes = ($InternalDisks.BusType | Select-Object -Unique) -join ", "

$HasHDD = $InternalDisks.MediaType -contains "HDD"
$HasSSD = $InternalDisks.MediaType -contains "SSD"
$IsNVMe = $InternalDisks.BusType -contains "NVMe"

$HardwareClass = "Legacy/Unknown"
if ($IsNVMe) { 
    $HardwareClass = "Modern (NVMe SSD)" 
} elseif ($HasSSD -and -not $HasHDD) {
    $HardwareClass = "Modern (SATA SSD)"
} elseif ($HasHDD) {
    $HardwareClass = "Legacy/Hybrid (HDD Present)"
}

# --- Registry Audit ---
$DelayVal = "Missing"
$IdleVal  = "Missing"

# Only attempt audit if we successfully resolved a Path
if ($null -ne $RegPath -and (Test-Path $RegPath)) {
    $Properties = Get-ItemProperty -Path $RegPath -ErrorAction SilentlyContinue
    if ($null -ne $Properties.StartupDelayInMSec) { $DelayVal = $Properties.StartupDelayInMSec }
    if ($null -ne $Properties.WaitForIdleState)   { $IdleVal  = $Properties.WaitForIdleState }
} elseif ($null -ne $RegPath) {
    $ErrorStatus = "Registry path 'Serialize' does not exist for user"
}

$CurrentStatus = if ($DelayVal -eq 0 -and $IdleVal -eq 0) { "Optimized" } else { "Standard/Not Set" }

# --- Create Report ---
$Report = [PSCustomObject]@{
    ComputerName  = $env:COMPUTERNAME
    TargetUser    = if ($null -ne $LoggedOnUser) { $LoggedOnUser } else { "N/A" }
    UserSID       = if ($null -ne $UserSID) { $UserSID } else { "N/A" }
    HardwareClass = $HardwareClass
    DiskDetails   = "$MediaTypes ($BusTypes)"
    RegistryState = $CurrentStatus
    DelayValue    = $DelayVal
    IdleWaitValue = $IdleVal
    DetectionLogs = $ErrorStatus
    Timestamp     = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
}

return $Report