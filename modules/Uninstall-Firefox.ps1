# ==========================================
# HELPERS
# ==========================================
function Find-FirefoxUninstaller {
    # Define common locations for the helper.exe
    $pf64 = [Environment]::GetFolderPath("ProgramFiles")
    $pf32 = [Environment]::GetFolderPath("ProgramFilesX86")

    $possiblePaths = @(
        (Join-Path $pf64 "Mozilla Firefox\uninstall\helper.exe"),
        (Join-Path $pf32 "Mozilla Firefox\uninstall\helper.exe"),
        (Join-Path $env:ProgramFiles "Mozilla Firefox\uninstall\helper.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Mozilla Firefox\uninstall\helper.exe")
    ) | Where-Object { $_ -and $_.Trim() -ne "" } | Select-Object -Unique

    foreach ($path in $possiblePaths) {
        if (Test-Path -LiteralPath $path) {
            return $path
        }
    }
    return $null
}

# ==========================================
# SCRIPT LOGIC
# ==========================================

$ComputerName = $env:COMPUTERNAME
$ResultStatus = "Failed"
$Message      = ""

# 1. Locate the Uninstaller
$HelperPath = Find-FirefoxUninstaller

if (-not $HelperPath) {
    $Message = "Firefox Uninstaller (helper.exe) not found."
    $ResultStatus = "Skipped"
}
else {
    # 2. Kill Firefox Process (Uninstalls often fail if the app is open)
    try {
        $RunningProcs = Get-Process -Name "firefox" -ErrorAction SilentlyContinue
        if ($RunningProcs) {
            $RunningProcs | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Seconds 2 # Give it a moment to release file locks
            $Message += "Firefox process terminated. "
        }
    } catch {
        $Message += "Could not kill Firefox process. "
    }

    # 3. Fire the Uninstaller
    try {
        # -ms = Mozilla Silent (Run without UI)
        $Process = Start-Process -FilePath $HelperPath -ArgumentList "-ms" -PassThru -Wait -ErrorAction Stop
        
        # 4. Validate Result
        # Check exit code or verify file removal
        if ($Process.ExitCode -eq 0) {
            $ResultStatus = "Success"
            $Message += "Uninstaller finished with Exit Code 0."
        }
        else {
            $ResultStatus = "CheckExitCode"
            $Message += "Uninstaller finished with Exit Code $($Process.ExitCode)."
        }
    }
    catch {
        $ResultStatus = "Error"
        $Message += "Failed to launch helper.exe: $($_.Exception.Message)"
    }
}

# ==========================================
# OUTPUT
# ==========================================
return [PSCustomObject]@{
    ComputerName = $ComputerName
    Action       = "Uninstall-Firefox"
    Status       = $ResultStatus
    Message      = $Message
    Timestamp    = (Get-Date).ToString("s")
}