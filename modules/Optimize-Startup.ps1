# --- Define Settings ---
$TargetSubKey = "Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize"
$Status = "No logged-in user detected"
$UserFound = $false

# 1. Detect the currently logged-in user by looking for the owner of explorer.exe
try {
    $Explorer = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'explorer.exe'" -ErrorAction Stop | Select-Object -First 1
    $OwnerInfo = Invoke-CimMethod -InputObject $Explorer -MethodName GetOwnerSid
    $UserSID = $OwnerInfo.Sid
    
    if ($null -ne $UserSID) {
        $UserFound = $true
        # Define the path using HKEY_USERS + the User's SID
        $RegPath = "Registry::HKEY_USERS\$UserSID\$TargetSubKey"

        # 2. Apply the registry changes
        if (-not (Test-Path $RegPath)) {
            New-Item -Path $RegPath -Force | Out-Null
        }

        Set-ItemProperty -Path $RegPath -Name "StartupDelayInMSec" -Value 0 -Type DWord
        Set-ItemProperty -Path $RegPath -Name "WaitForIdleState" -Value 0 -Type DWord
        
        $Status = "Optimized for SID: $UserSID"
    }
}
catch {
    $Status = "Error: $($_.Exception.Message)"
}

# --- Create Report ---
$Report = [PSCustomObject]@{
    ComputerName = $env:COMPUTERNAME
    Timestamp    = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    LoggedOnUser = if ($UserFound) { (New-Object System.Security.Principal.SecurityIdentifier($UserSID)).Translate([System.Security.Principal.NTAccount]).Value } else { "None" }
    UserSID      = $UserSID
    Status       = $Status
}

return $Report