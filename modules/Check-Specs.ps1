# 1. Get Computer System Info (Model, Manufacturer, Logged on User)
$SystemInfo = Get-CimInstance -ClassName Win32_ComputerSystem
$Processor  = Get-CimInstance -ClassName Win32_Processor

# 2. Get Total RAM
# Calculate sum of capacity of all memory sticks, divide by 1GB (1073741824 bytes) to get GB
$MemSticks = Get-CimInstance -ClassName Win32_PhysicalMemory
$TotalRamBytes = ($MemSticks | Measure-Object -Property Capacity -Sum).Sum
$TotalRamGB = [math]::Round($TotalRamBytes / 1GB, 2)

# 3. Get User Logic
$LoggedOnUser = $SystemInfo.UserName
$UserSID = $null
if ($LoggedOnUser) {
    try {
        $UserObj = New-Object System.Security.Principal.NTAccount($LoggedOnUser)
        $UserSID = $UserObj.Translate([System.Security.Principal.SecurityIdentifier]).Value
    }
    catch {
        $UserSID = "Could not resolve SID"
    }
}

# 4. Get Disk Details (SSD/HDD and Bus Type)
# using Get-PhysicalDisk (Available on Windows 8 / Server 2012 and newer)
try {
    $Disks = Get-PhysicalDisk | Where-Object { $_.MediaType -ne 'Unspecified' }
    $MediaTypes = ($Disks.MediaType | Select-Object -Unique) -join ", "
    $BusTypes   = ($Disks.BusType | Select-Object -Unique) -join ", "
}
catch {
    # Fallback for older OS
    $MediaTypes = "Unknown (WMI Legacy)"
    $BusTypes   = "Unknown"
}

# 5. Define Hardware/CPU Class
$HardwareClass = "{0} | {1}" -f $SystemInfo.Model, $SystemInfo.Manufacturer
$CpuDetails    = "{0} @ {1}MHz" -f $Processor.Name, $Processor.MaxClockSpeed

# 6. Registry/App Specific Placeholders
# (Replace these paths with the actual Registry keys you are auditing)
$CurrentStatus = "Not Configured" # e.g., Get-ItemProperty -Path HKLM:\Software\MyApp -Name Status
$DelayVal      = 0                # e.g., Get-ItemProperty ... -Name Delay
$IdleVal       = 0                # e.g., Get-ItemProperty ... -Name IdleWait
$ErrorStatus   = "None"

# 7. Build the Report Object
$Report = [PSCustomObject]@{
    ComputerName    = $env:COMPUTERNAME
    TargetUser      = if ($null -ne $LoggedOnUser) { $LoggedOnUser } else { "N/A" }
    UserSID         = if ($null -ne $UserSID) { $UserSID } else { "N/A" }
    TotalRAM_GB     = $TotalRamGB
    CPU_Details     = $CpuDetails
    HardwareClass   = $HardwareClass
    DiskDetails     = "$MediaTypes ($BusTypes)"
    RegistryState   = $CurrentStatus
    DelayValue      = $DelayVal
    IdleWaitValue   = $IdleVal
    DetectionLogs   = $ErrorStatus
    Timestamp       = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
}

return $Report