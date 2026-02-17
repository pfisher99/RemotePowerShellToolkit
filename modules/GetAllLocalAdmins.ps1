# --- Configuration ---
# Well-known SID for the "Administrators" group (works across all languages)
$AdminGroupSID = "S-1-5-32-544" 

try {
    # Get the local group name using the SID (handles renaming or language differences)
    $AdminGroupName = (Get-LocalGroup | Where-Object { $_.SID -eq $AdminGroupSID }).Name

    # Get the members of that group
    $AdminMembers = Get-LocalGroupMember -Group $AdminGroupName -ErrorAction Stop
    
    # Extract just the names (e.g., "DOMAIN\User" or "Computer\User")
    $AdminNames = $AdminMembers | Select-Object -ExpandProperty Name
    $AdminCount = $AdminNames.Count
}
catch {
    # Handle errors (usually permission issues if not run as Admin)
    $AdminNames = "Error: $($_.Exception.Message)"
    $AdminCount = 0
}

# --- Create Report ---
$Report = [PSCustomObject]@{
    ComputerName = $env:COMPUTERNAME
    Timestamp    = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    AdminGroup   = $AdminGroupName
    MemberCount  = $AdminCount
    LocalAdmins  = $AdminNames -join ", "
}

return $Report