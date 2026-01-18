function Invoke-SelfUpdate {
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [ValidateScript({ Test-Path $_ })]
        [string]$SourcePath,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ModuleName = "SelfupdateModule",

        [Parameter()]
        [System.Management.Automation.ArgumentCompleter({
                param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
                $env:PSModulePath -split [System.IO.Path]::PathSeparator |
                Where-Object { $_ -like "$wordToComplete*" } |
                ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_) }
            })]
        [string]$DestinationPath
    )

    begin {
        Write-Verbose "Starting self-update for module: $ModuleName"
        
        # Determine destination path if not provided
        if (-not $DestinationPath) {
            $modulePaths = $env:PSModulePath -split [System.IO.Path]::PathSeparator
            $DestinationPath = $modulePaths | Where-Object { 
                $_ -match 'Documents.*PowerShell.*Modules' -or $_ -match 'OneDrive.*Documents.*PowerShell.*Modules'
            } | Select-Object -First 1
            
            if (-not $DestinationPath) {
                $DestinationPath = $modulePaths | Select-Object -First 1
            }
        }
        
        Write-Verbose "Destination path: $DestinationPath"
    }

    process {
        try {
            # Construct full paths
            $sourceModulePath = Join-Path -Path $SourcePath -ChildPath $ModuleName
            $destModulePath = Join-Path -Path $DestinationPath -ChildPath $ModuleName
            $hashFile = Join-Path -Path $sourceModulePath -ChildPath 'folderhash.txt'

            # Validate source module exists
            if (-not (Test-Path -LiteralPath $sourceModulePath -PathType Container)) {
                Write-Error "Source module path not found: $sourceModulePath"
                return
            }

            # Get remote hash
            if (-not (Test-Path -LiteralPath $hashFile -PathType Leaf)) {
                Write-Warning "Hash file not found at: $hashFile. Update will proceed without hash validation."
                $remoteHash = $null
            }
            else {
                $remoteHash = Get-Content -LiteralPath $hashFile -Raw -ErrorAction Stop | ForEach-Object { $_.Trim() }
                Write-Verbose "Remote hash: $remoteHash"
            }

            # Get local module and hash
            $localModule = Get-Module -Name $ModuleName -ListAvailable | Select-Object -First 1
            $localHash = $null
            
            if ($localModule -and $localModule.ModuleBase -and (Test-Path -LiteralPath $localModule.ModuleBase)) {
                $localHash = Get-FolderContentHash -FolderPath $localModule.ModuleBase
                Write-Verbose "Local hash: $localHash"
            }

            # Determine if update is needed
            $shouldUpdate = (-not $localHash) -or (-not $remoteHash) -or ($remoteHash -ne $localHash)

            if (-not $shouldUpdate) {
                Write-Host "Module '$ModuleName' is already up-to-date. (Hash: $localHash)" -ForegroundColor Cyan
                return
            }

            # Perform update
            Write-Host "Updating module '$ModuleName' from $sourceModulePath to $destModulePath..." -ForegroundColor Yellow

            # Ensure destination directory exists
            if (-not (Test-Path -LiteralPath $destModulePath)) {
                New-Item -ItemType Directory -Path $destModulePath -Force -ErrorAction Stop | Out-Null
            }

            # Cross-platform copy
            if ($IsWindows -and (Get-Command robocopy.exe -ErrorAction SilentlyContinue)) {
                # Use robocopy on Windows for efficiency
                $rbArgs = @(
                    "`"$sourceModulePath`""
                    "`"$destModulePath`""
                    '/MIR'      # Mirror directory tree
                    '/FFT'      # Assume FAT file times
                    '/Z'        # Restartable mode
                    '/R:2'      # Retry 2 times
                    '/W:2'      # Wait 2 seconds between retries
                    '/NP'       # No progress
                    '/NDL'      # No directory list
                    '/NFL'      # No file list
                    '/NJH'      # No job header
                    '/NJS'      # No job summary
                )
                
                $result = & robocopy.exe $rbArgs 2>&1
                $exitCode = $LASTEXITCODE
                
                # Robocopy exit codes: 0-7 are success, 8+ are errors
                if ($exitCode -ge 8) {
                    Write-Error "Robocopy failed with exit code $exitCode. Output: $result"
                    return
                }
            }
            else {
                # Use Copy-Item for cross-platform compatibility
                if (-not (Test-Path -LiteralPath $sourceModulePath -PathType Container)) {
                    New-Item -ItemType Directory -Path $sourceModulePath -Force
                }
                $sourceGlob = Join-Path -Path $sourceModulePath -ChildPath '*'
                Copy-Item -Path $sourceGlob -Destination $destModulePath -Recurse -Force -ErrorAction Stop
            }

            # Reload module
            if (Get-Module -Name $ModuleName) {
                Remove-Module -Name $ModuleName -Force -ErrorAction SilentlyContinue
            }
            Import-Module -Name $ModuleName -Force -ErrorAction Stop -Verbose

            Write-Host "Module '$ModuleName' updated and reloaded successfully. (Hash: $remoteHash)" -ForegroundColor Green
        }
        catch {
            Write-Error "Error during self-update: $($_.Exception.Message)`n$($_.ScriptStackTrace)"
        }
    }
}
