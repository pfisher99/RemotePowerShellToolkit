# RemotePowerShellToolkit

RemotePowerShellToolkit runs one PowerShell payload script across many Windows computers, then exports a consolidated CSV report.

## Primary Script
`Invoke-ADScript.ps1`

## What This Script Does
1. Builds a target list from one source:
   - Active Directory (`-AllComputers`)
   - Text file (`-Computers`)
   - Single computer (`-Computer`)
2. Pings targets in parallel (runspace pool: up to 100 workers).
3. Runs your payload script on online targets via `Invoke-Command`.
4. Collects payload output and exports a final report CSV.
5. Exports connection failures to a separate errors CSV.

## Prerequisites
1. Windows PowerShell environment that supports remoting to targets.
2. WinRM enabled and reachable for target machines.
3. Administrative permissions for remote execution on targets.
4. AD cmdlets available (RSAT Active Directory tools) when using `-AllComputers`.
5. ICMP (ping) allowed if you want machines to pass Stage 2 connectivity checks.

## Required In-File Configuration
When running `-AllComputers` without `-IncludeServers`, you must edit `Invoke-ADScript.ps1` and set the OU exclusion value in Stage 1.

```powershell
# REQUIRED: Set this to the OU Distinguished Name you want to exclude when servers are not included.
# Example: OU=Servers,OU=Computer Objects,DC=contoso,DC=com
$IgnoreOU = "<SET_ME: OU=Servers,OU=Computer Objects,DC=contoso,DC=com>"
```

If the placeholder remains, the script intentionally throws an error and exits.

## Parameters
| Parameter | Type | Required | Description |
| :--- | :--- | :--- | :--- |
| `-ScriptPath` | String | Yes | Path to payload `.ps1` file to execute remotely. |
| `-AllComputers` | Switch | No | AD mode: query enabled Windows computers active in the last `MaxDaysInactive` days. |
| `-IncludeServers` | Switch | No | With `-AllComputers`, include server OS objects. Without this switch, OU exclusion is applied. |
| `-Computers` | String | No | Path to text file of computer names, one per line. |
| `-Computer` | String | No | Single computer target. |
| `-ResolveEmails` | Switch | No | If payload has `User`, `UserName`, or `Username`, attempts LDAP lookup and adds `UserEmail`. |
| `-MaxDaysInactive` | Int | No | AD password age filter in days. Default: `60`. |
| `-TimeoutMS` | Int | No | Ping timeout and session option timeouts in milliseconds. Default: `2000`. |
| `-OutputCsvPath` | String | No | Output CSV path. Default: `.\InvokeReport.csv`. |

Target source rule: provide one source (`-AllComputers`, `-Computers`, or `-Computer`). If none are provided, the script exits with an error.

## Execution Stages
1. Stage 1 - Target Acquisition
   - File mode: reads and trims entries from `-Computers`.
   - AD mode: queries `Get-ADComputer` with enabled Windows filter and password age cutoff.
   - Single mode: uses `-Computer`.
2. Stage 2 - Parallel Connectivity Check
   - Pings each target in parallel.
   - Keeps online systems, skips offline systems.
3. Stage 3 - Remote Execution
   - Runs payload with `Invoke-Command -FilePath`.
4. Stage 4 - Result Processing and Export
   - Removes remoting metadata fields from payload output.
   - Optionally resolves email by username field.
   - Writes final report CSV.
5. Stage 5 - Error Export
   - Writes connection failures to `<report>_Errors.csv` (or `<report>.Errors.csv` fallback).

## Payload Script Contract
Your payload script should return objects (`[PSCustomObject]` recommended). Best practices:
1. Include a `ComputerName` property in payload output. The orchestrator removes remoting metadata like `PSComputerName`.
2. Keep output schema consistent across targets for clean CSV columns.
3. Return nothing only when you intentionally want to omit that machine from the final report.
4. For `-ResolveEmails`, include one of:
   - `User`
   - `UserName`
   - `Username`

## Usage Examples
### 1. AD Workstations Only
```powershell
.\Invoke-ADScript.ps1 -ScriptPath ".\modules\Check-Specs.ps1" -AllComputers
```

### 2. AD Including Servers
```powershell
.\Invoke-ADScript.ps1 -ScriptPath ".\modules\Check-Specs.ps1" -AllComputers -IncludeServers
```

### 3. Targets from File
```powershell
.\Invoke-ADScript.ps1 -ScriptPath ".\modules\Check-InstalledPrinters.ps1" -Computers "C:\Temp\targets.txt"
```

### 4. Single Computer
```powershell
.\Invoke-ADScript.ps1 -ScriptPath ".\modules\Clean.ps1" -Computer "WS-0142"
```

### 5. Resolve Emails in Output
```powershell
.\Invoke-ADScript.ps1 -ScriptPath ".\modules\IsFirefoxInstalled.ps1" -AllComputers -ResolveEmails
```

### 6. Custom Report Path and Timeout
```powershell
.\Invoke-ADScript.ps1 -ScriptPath ".\modules\CheckHDDorSSD.ps1" -AllComputers -TimeoutMS 4000 -OutputCsvPath ".\Reports\StorageAudit.csv"
```

## Output Files
1. Main report:
   - Default: `.\InvokeReport.csv`
   - Contains payload-returned data from online, successfully invoked targets.
2. Error report:
   - Usually: `.\InvokeReport_Errors.csv` (or based on your custom output name)
   - Contains target name, exception message, and category for connection/execution failures.

## Example Payloads
Payload examples are available in `modules/`:
- `modules/Check-BartenderInstalled.ps1`
- `modules/Check-InstalledPrinters.ps1`
- `modules/Check-Specs.ps1`
- `modules/CheckHDDorSSD.ps1`
- `modules/Clean.ps1`
- `modules/GetAllLocalAdmins.ps1`
- `modules/GetLocalAdmins.ps1`
- `modules/IsFirefoxInstalled.ps1`
- `modules/Optimize-Startup.ps1`
- `modules/Test.ps1`
- `modules/Uninstall-Firefox.ps1`

## Data Hygiene Notes
The repo uses placeholders where environment-specific values are expected:
1. `Invoke-ADScript.ps1`: `"<SET_ME: ...>"`
2. `modules/GetLocalAdmins.ps1`: `"<DOMAIN_NETBIOS>\..."`
3. `modules/IsFirefoxInstalled.ps1`: `"<ORG_ADMIN_ACCOUNT>"`

Replace placeholders with your environment values before production use.

## Troubleshooting
1. `IgnoreOU` placeholder error
   - Cause: You ran `-AllComputers` without `-IncludeServers` and did not edit `$IgnoreOU`.
   - Fix: Edit Stage 1 in `Invoke-ADScript.ps1`.
2. `AD Query Failed`
   - Cause: Missing AD tools, insufficient rights, or AD connectivity issue.
   - Fix: Verify RSAT/permissions and domain connectivity.
3. No targets found
   - Cause: Input source empty/filter too strict.
   - Fix: Check file contents, `-MaxDaysInactive`, and AD filters.
4. No computers online
   - Cause: ICMP blocked or hosts unreachable.
   - Fix: Validate DNS/routing/firewall and host availability.
5. Empty main report but errors file exists
   - Cause: Remote execution/connectivity failures.
   - Fix: Inspect `_Errors.csv` for per-host failure details.
