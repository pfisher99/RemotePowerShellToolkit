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

# 2. Get all printers visible to the current context
$Printers = Get-Printer

# 3. Build the Report Array
$Report = @()

foreach ($P in $Printers) {
    $Report += [PSCustomObject]@{
        ComputerName = $env:COMPUTERNAME
        User         = $ConsoleUser
        PrinterName  = $P.Name
        Server       = $P.ComputerName
        PortName     = $P.PortName
        DriverName   = $P.DriverName
        Type         = $P.Type       # Local vs Connection
        Shared       = $P.Shared
        Location     = $P.Location
    }
}

# 4. Return the result
return $Report