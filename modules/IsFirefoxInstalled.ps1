# ==========================================
# HELPERS
# ==========================================
function Test-FirefoxInstalled {
    # Registry-based detection
    $uninstallKeys = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    foreach ($key in $uninstallKeys) {
        try {
            $hit = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue |
                Where-Object { $_.DisplayName -and $_.DisplayName -like "Mozilla Firefox*" } |
                Select-Object -First 1
            if ($hit) { return $true }
        } catch { }
    }
    
    # Path-based fallback
    $pf64 = [Environment]::GetFolderPath("ProgramFiles")
    $pf32 = [Environment]::GetFolderPath("ProgramFilesX86")

    $possiblePaths = @(
        (Join-Path $pf64 "Mozilla Firefox\firefox.exe"),
        (Join-Path $pf32 "Mozilla Firefox\firefox.exe"),
        (Join-Path $env:ProgramFiles "Mozilla Firefox\firefox.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Mozilla Firefox\firefox.exe")
    ) | Where-Object { $_ -and $_.Trim() -ne "" } | Select-Object -Unique

    foreach ($p in $possiblePaths) {
        if (Test-Path -LiteralPath $p) { return $true }
    }

    return $false
}

function Test-FirefoxRunning {
    try {
        return [bool](Get-Process -Name "firefox" -ErrorAction SilentlyContinue | Select-Object -First 1)
    } catch { return $false }
}

function Get-FirefoxLastRun {
    # 1. Check if running now (Most accurate 'current' state)
    if (Test-FirefoxRunning) {
        return (Get-Date)
    }

    # 2. Check Windows Prefetch (Best forensic method for closed apps)
    # Requires Admin/System rights (which this script has)
    try {
        $prefetch = Get-ChildItem -Path "C:\Windows\Prefetch\FIREFOX.EXE-*.pf" -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTime -Descending |
                    Select-Object -First 1
        
        if ($prefetch) { 
            return $prefetch.LastWriteTime 
        }
    } catch { }

    return $null
}

# ==========================================
# SCRIPT LOGIC
# ==========================================

# 1. Check if Installed
if (-not (Test-FirefoxInstalled)) {
    return
}

# 2. Get User (Current Interactive OR Last Logged On)
$CurrentLoggedOnUser = $null
$UserStatus = "Current"

# --- CONFIG: USERS TO IGNORE ---
# Add your username, generic admins, or the account running the script here.
# We automatically include the current script runner ($env:USERNAME) to prevent the "Observer Effect".
$IgnoreList = @("Administrator", "<ORG_ADMIN_ACCOUNT>", $env:USERNAME, "MWService", 'MSSQL$AUTODESKVAULT', "DefaultAppPool") 
# -------------------------------

# Try 1: Get the currently active user (Console User)
try {
    $Interactive = (Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue).UserName
    
    # Only accept the interactive user if they are NOT in the ignore list
    if ($Interactive) {
        $InteractiveName = $Interactive.Split('\')[-1]
        if ($InteractiveName -notin $IgnoreList) {
            $CurrentLoggedOnUser = $Interactive
        }
    }
} catch {}

# Try 2: If no valid interactive user, check User Profiles history
if ([string]::IsNullOrWhiteSpace($CurrentLoggedOnUser)) {
    $UserStatus = "LastKnown"
    try {
        # Get profiles, excluding System, Special, and anyone in our IgnoreList
        $LastProfile = Get-CimInstance -ClassName Win32_UserProfile -ErrorAction SilentlyContinue | 
            Where-Object { 
                -not $_.Special -and 
                $_.LastUseTime -and 
                ($_.LocalPath.Split('\')[-1] -notin $IgnoreList) # <--- The Magic Fix
            } | 
            Sort-Object LastUseTime -Descending | 
            Select-Object -First 1

        if ($LastProfile) {
            # Method A: Try to resolve SID to "DOMAIN\User"
            try {
                $Sid = [System.Security.Principal.SecurityIdentifier]::new($LastProfile.SID)
                $CurrentLoggedOnUser = $Sid.Translate([System.Security.Principal.NTAccount]).Value
            }
            catch {
                # Method B: Fallback to folder name
                $CurrentLoggedOnUser = $LastProfile.LocalPath | Split-Path -Leaf
            }
        }
    } catch {}
}

# Fallback: If still nothing (or only admins were found)
if (-not $CurrentLoggedOnUser) {
    $CurrentLoggedOnUser = "Unknown/OnlyAdmins"
    $UserStatus = "None"
}

# 3. Get Last Run Time (New Step)
$LastRun = Get-FirefoxLastRun
$LastRunStr = if ($LastRun) { $LastRun.ToString("yyyy-MM-dd HH:mm:ss") } else { "Unknown" }

# 4. Create the Result Object
$Report = [PSCustomObject]@{
    ComputerName     = $env:COMPUTERNAME
    User             = $CurrentLoggedOnUser
    UserStatus       = $UserStatus
    FirefoxInstalled = $true
    FirefoxRunning   = (Test-FirefoxRunning)
    LastRunTime      = $LastRunStr
    Timestamp        = (Get-Date).ToString("s")
}

return $Report
