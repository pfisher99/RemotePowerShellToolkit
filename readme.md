# High-Speed Bulk Script Executor

A powerful PowerShell orchestrator designed to run *other* PowerShell scripts (payloads) against large numbers of computers. It handles target acquisition (via Active Directory or text files), verifies connectivity using multi-threading, executes the payload, and compiles a unified CSV report.

## 🚀 Key Features

* **Target Flexibility:** Import targets from a text file, a single computer name, or query Active Directory dynamically.
* **Smart AD Filtering:** When using AD, it automatically ignores computers inactive for X days (default: 60) to avoid wasting time on dead objects.
* **Multi-Threaded Connectivity Check:** Uses `Runspaces` to ping hundreds of computers in seconds before attempting execution. Only "Live" targets are passed to the execution stage.
* **Automatic Email Resolution:** Optionally attempts to resolve user email addresses from Active Directory if the output contains usernames.
* **Separate Error Logging:** Successfully executed data goes to one CSV; connection failures are logged to a separate `_Errors.csv` file.

## 📋 Prerequisites

1.  **Active Directory Module:** The computer running this script must have RSAT (Remote Server Administration Tools) installed to use the AD parameters.
2.  **Permissions:** You must have administrative privileges on the target machines to use `Invoke-Command` (WinRM).
3.  **Network:** WinRM (Port 5985/5986) and ICMP (Ping) must be allowed through firewalls.

## ⚙️ Parameters

| Parameter | Type | Required | Description |
| :--- | :--- | :--- | :--- |
| `-ScriptPath` | String | **Yes** | Path to the `.ps1` script you want to run on the targets. |
| `-AllComputers` | Switch | No | Queries AD for all enabled Windows computers active in the last `MaxDaysInactive`. |
| `-IncludeServers` | Switch | No | If used with `-AllComputers`, includes Server OS (by default, servers are excluded via OU filter). |
| `-Computers` | String | No | Path to a `.txt` file containing a list of computer names (one per line). |
| `-Computer` | String | No | Target a single specific computer name. |
| `-ResolveEmails` | Switch | No | Attempts to find the email address for users found in the output (looks for `User`, `UserName`, or `Username` properties). |
| `-MaxDaysInactive` | Int | No | Filter out AD computers that haven't set their password in this many days. Default: `60`. |
| `-OutputCsvPath` | String | No | Path for the final report. Default: `.\InvokeReport.csv`. |
| `-TimeoutMS` | Int | No | Timeout for Pings and Connection attempts in milliseconds. Default: `2000`. |

## 📖 Usage Examples

### 1. Basic AD Audit (Workstations Only)
Runs `audit.ps1` against all workstations active in the last 60 days (after setting `$IgnoreOU` in the script).
```powershell
.\Orchestrator.ps1 -ScriptPath ".\audit.ps1" -AllComputers
```

### 2. Audit All Machines (Including Servers)
Runs the script against workstations AND servers.
```powershell
.\Orchestrator.ps1 -ScriptPath ".\patch-check.ps1" -AllComputers -IncludeServers
```

### 3. Target Specific List from File
Runs the script against computers listed in `targets.txt`.
```powershell
.\Orchestrator.ps1 -ScriptPath ".\inventory.ps1" -Computers "C:\Temp\targets.txt"
```

### 4. Resolve Emails for User Reports
If your `audit.ps1` returns a username, this switch will look up their email in AD and add it to the CSV.
```powershell
.\Orchestrator.ps1 -ScriptPath ".\get-logged-on-users.ps1" -AllComputers -ResolveEmails
```

## ⚠️ Configuration Note

**Required OU Exclusion Setting:**
In **Stage 1** of the script (AD Mode), there is a required in-file variable used to exclude servers by OU when `-IncludeServers` is *not* used:

```powershell
$IgnoreOU = "<SET_ME: OU=Servers,OU=Computer Objects,DC=contoso,DC=com>"
```

**Action Required:** Edit this value directly in `Invoke-ADScript.ps1` before running `-AllComputers` without `-IncludeServers`. The script now throws an error if the placeholder is still present.

## 📝 How It Works

1.  **Stage 1: Acquisition:** The script compiles a list of `$PotentialTargets` based on your input (File, Single, or AD).
2.  **Stage 2: Connectivity:** It spins up a thread pool (100 threads) to ping all targets simultaneously.
    * *Result:* Creates a list of `$LiveTargets` (Online) and `$Offline` (Skipped).
3.  **Stage 3: Execution:** Uses `Invoke-Command` to push the `-ScriptPath` file to all `$LiveTargets` in parallel.
4.  **Stage 4: Export:**
    * Results are cleaned (removes PS remoting metadata).
    * If `-ResolveEmails` is on, LDAP lookups occur.
    * Data is saved to CSV.
5.  **Stage 5: Error Handling:** Any machine that failed during the Execution stage (WinRM errors) is captured and exported to a separate `_Errors.csv`.
