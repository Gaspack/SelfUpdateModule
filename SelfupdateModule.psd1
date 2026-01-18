

@{
    ModuleVersion        = '1.1.10'
    GUID                 = 'd41cf9db-c303-49a7-ab7b-993b38b58d1c'
    Author               = ''
    Description          = 'A PowerShell module that updates'
    RootModule           = 'SelfupdateModule.psm1'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = "Desktop", "Core"
    FileList             = @(
        'SelfupdateModule.psm1',
        'Public/Get-FolderContentHash.ps1',
        'Public/Invoke-SelfUpdate.ps1'
    )
    FunctionsToExport    = @(
        'Get-FolderContentHash',
        'Invoke-SelfUpdate'
    )
}
