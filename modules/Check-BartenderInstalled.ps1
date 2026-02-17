 <#
    .SYNOPSIS
        Detects whether Seagull Scientific BarTender appears to be installed.

    .DESCRIPTION
        Checks common install folders:
          - C:\Program Files\Seagull\
          - C:\Program Files (x86)\Seagull\
        Optionally checks shared data folder:
          - C:\ProgramData\Seagull\

        Returns a PSCustomObject with detection status and paths.

    .OUTPUTS
        PSCustomObject
    #>

    # 1. Detect the actual logged-on human (Console User)
    # We use CIM/WMI because $env:USERNAME often returns "SYSTEM" or "Admin" if run remotely.
    $ComputerInfo = Get-CimInstance -ClassName Win32_ComputerSystem
    $ConsoleUser = $ComputerInfo.UserName

    # Basic cleanup to remove Domain prefix (e.g., "CORP\JSmith" -> "JSmith")
    if (-not [string]::IsNullOrWhiteSpace($ConsoleUser)) {
        $ConsoleUser = $ConsoleUser.Split('\')[-1]
    } else {
        $ConsoleUser = "NoUser/System"
    }

    # 2. Define common Seagull/BarTender paths
    $Candidates = @(
        "C:\Program Files\Seagull",
        "C:\Program Files (x86)\Seagull"
    )

    $ProgramDataPath = "C:\ProgramData\Seagull"

    # 3. Detect folder existence
    $FoundInstallPaths = @()
    foreach ($Path in $Candidates) {
        if (Test-Path -Path $Path) {
            $FoundInstallPaths += $Path
        }
    }

    $ProgramDataPresent = Test-Path -Path $ProgramDataPath

    # 4. (Optional) Light validation: look for common executables if install folder found
    # This stays cheap, but gives more confidence than just folder existence.
    $ExeHits = @()
    if ($FoundInstallPaths.Count -gt 0) {
        $ExeNames = @("BarTender.exe", "PrintStation.exe", "Commander.exe", "IntegrationBuilder.exe")
        foreach ($BasePath in $FoundInstallPaths) {
            foreach ($Exe in $ExeNames) {
                $Hit = Get-ChildItem -Path $BasePath -Filter $Exe -Recurse -ErrorAction SilentlyContinue |
                       Select-Object -First 1 -ExpandProperty FullName
                if ($Hit) { $ExeHits += $Hit }
            }
        }
    }

    # 5. Build the Report Object
    $Detected = ($FoundInstallPaths.Count -gt 0) -or $ProgramDataPresent -or ($ExeHits.Count -gt 0)

    $RegKeys = $null

    if ($Detected) {
        $RegKeys = @{}; (Get-Item 'HKLM:\SOFTWARE\Seagull Scientific\BarTender\Licensing').GetValueNames() | ForEach-Object { $RegKeys[$_] = (Get-Item 'HKLM:\SOFTWARE\Seagull Scientific\BarTender\Licensing').GetValue($_) }
    }
    
    $Report = [PSCustomObject]@{
        ComputerName        = $env:COMPUTERNAME
        User                = $ConsoleUser
        BarTenderDetected   = $Detected
        InstallPathsFound   = $FoundInstallPaths
        ProgramDataPresent  = $ProgramDataPresent
        ExecutablesFound    = $ExeHits
        RegistryKeys        = if($RegKeys){ ($RegKeys.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join [Environment]::NewLine } else { $null }
    }

    # 6. Return the result
    return $Report