<#
.SYNOPSIS
    Domain Computer Cleanup with Result Object
.DESCRIPTION
    Cleans temp files and returns a PSCustomObject with space savings stats.
#>

$ErrorActionPreference = "SilentlyContinue"

$DriveInfoStart = Get-Volume -DriveLetter C
$StartFree = $DriveInfoStart.SizeRemaining

Stop-Service -Name wuauserv -Force
Stop-Service -Name bits -Force
Stop-Service -Name cryptsvc -Force

# System Temp & Prefetch
Remove-Item -Path "C:\Windows\Temp\*" -Recurse -Force
Remove-Item -Path "C:\Windows\Prefetch\*" -Recurse -Force

# Windows Update Cache (SoftwareDistribution)
Remove-Item -Path "C:\Windows\SoftwareDistribution\Download\*" -Recurse -Force

# User Temp Folders (Iterate all profiles)
$UserProfiles = Get-ChildItem "C:\Users" -Directory
$CleanedUsersList = New-Object System.Collections.Generic.List[string]
foreach ($User in $UserProfiles) {
    $TempPath = "$($User.FullName)\AppData\Local\Temp\*"
    if (Test-Path $TempPath) {
        Remove-Item -Path $TempPath -Recurse -Force
        $CleanedUsersList.Add($User.Name)
    }
}

Start-Service -Name wuauserv
Start-Service -Name bits
Start-Service -Name cryptsvc

$DriveInfoEnd = Get-Volume -DriveLetter C
$EndFree = $DriveInfoEnd.SizeRemaining
$BytesCleaned = $EndFree - $StartFree

if ($BytesCleaned -lt 0) { $BytesCleaned = 0 }

$Report = [PSCustomObject]@{
    ComputerName     = $env:COMPUTERNAME
    Timestamp        = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    StartFreeSpaceGB = [math]::Round($StartFree / 1GB, 2)
    EndFreeSpaceGB   = [math]::Round($EndFree / 1GB, 2)
    CleanedMB        = [math]::Round($BytesCleaned / 1MB, 2)
    ServiceStatus    = (Get-Service wuauserv).Status
    ProfilesCleaned  = $CleanedUsersList -join ", "
}

return $Report