# --- Configuration ---
$AdminGroupSID = "S-1-5-32-544" # Well-known SID for Administrators
$ExcludedDomainGroup = "<DOMAIN_NETBIOS>\Domain Admins" # Placeholder, e.g. CONTOSO\Domain Admins
$ExcludedDomainAdministrator = "<DOMAIN_NETBIOS>\Administrator" # Placeholder, e.g. CONTOSO\Administrator

try {
    # Get the local group name using the SID
    $AdminGroupName = (Get-LocalGroup | Where-Object { $_.SID -eq $AdminGroupSID }).Name

    # Get the members of the group
    $AllMembers = Get-LocalGroupMember -Group $AdminGroupName -ErrorAction Stop
    
    # Filter the list
    $FilteredNames = $AllMembers | Where-Object { 
        # Exclude specific Domain Admin group
        $_.Name -ne $ExcludedDomainGroup -and 
        # Exclude Local Accounts (Names starting with the Computer Name)
        $_.Name -notlike "$env:COMPUTERNAME\*" -and
        $_.Name -notlike $ExcludedDomainAdministrator
    } | Select-Object -ExpandProperty Name

    # Handle case where filter removes everyone
    if ($null -eq $FilteredNames) { $FilteredNames = @() }

    $AdminCount = $FilteredNames.Count
}
catch {
    $FilteredNames = "Error: $($_.Exception.Message)"
    $AdminCount = 1
}
$Report = $null
# --- Create Report Only if Entries Exist ---
if ($AdminCount -gt 0) {
    $Report = [PSCustomObject]@{
        ComputerName = $env:COMPUTERNAME
        Timestamp    = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
        AdminGroup   = $AdminGroupName
        MemberCount  = $AdminCount
        LocalAdmins  = $FilteredNames -join ", " 
    }
}

    return $Report
