function Get-FolderContentHash {
    <#
    .SYNOPSIS
        Computes a SHA256 hash of all files in a folder.
    
    .DESCRIPTION
        Recursively hashes all files in a folder (excluding hash.txt) and creates a combined hash.
        The hash is written to hash.txt in the folder for caching.
    
    .PARAMETER FolderPath
        The path to the folder to hash.
    
    .PARAMETER ExcludePatterns
        File patterns to exclude from hashing (default: 'hash.txt').
    
    .EXAMPLE
        Get-FolderContentHash -FolderPath "C:\MyModule"
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateNotNullOrEmpty()]
        [Alias('Path', 'FullName')]
        [string]$FolderPath,

        [Parameter()]
        [string[]]$ExcludePatterns = @('folderhash.txt')
    )

    begin {
        $sha256 = [System.Security.Cryptography.SHA256]::Create()
        $stringBuilder = [System.Text.StringBuilder]::new()
    }

    process {
        try {
            # Validate folder exists
            if (-not (Test-Path -LiteralPath $FolderPath -PathType Container)) {
                Write-Error "Folder not found or is not a directory: $FolderPath"
                return $null
            }

            # Get normalized base path
            $basePath = (Get-Item -LiteralPath $FolderPath -Force).FullName
            $basePath = $basePath.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
            $baseLength = $basePath.Length + 1

            Write-Verbose "Computing hash for folder: $basePath"

            # Get all files, sorted by relative path for consistency
            $files = Get-ChildItem -LiteralPath $basePath -File -Recurse -Force -ErrorAction Stop |
            Where-Object { 
                $fileName = $_.Name
                -not ($ExcludePatterns | Where-Object { $fileName -like $_ })
            } |
            Sort-Object { $_.FullName.Substring($baseLength) }

            if (-not $files) {
                Write-Warning "No files found in folder: $basePath"
                return $null
            }

            Write-Verbose "Hashing $($files.Count) files..."

            # Build combined hash string efficiently with StringBuilder
            $null = $stringBuilder.Clear()
            $fileCount = 0

            foreach ($file in $files) {
                $relativePath = $file.FullName.Substring($baseLength)
                
                # Compute file hash using streaming to handle large files
                try {
                    $fileStream = [System.IO.File]::OpenRead($file.FullName)
                    try {
                        $fileHashBytes = $sha256.ComputeHash($fileStream)
                        $fileHash = [BitConverter]::ToString($fileHashBytes) -replace '-', ''
                    }
                    finally {
                        $fileStream.Dispose()
                    }

                    # Append to combined string (use | as separator)
                    if ($stringBuilder.Length -gt 0) {
                        $null = $stringBuilder.Append('|')
                    }
                    $null = $stringBuilder.Append($relativePath).Append(':').Append($fileHash)
                    $fileCount++
                }
                catch {
                    Write-Warning "Failed to hash file '$($file.FullName)': $($_.Exception.Message)"
                    continue
                }
            }

            if ($stringBuilder.Length -eq 0) {
                Write-Warning "No files were successfully hashed"
                return $null
            }

            # Compute final folder hash
            $combinedBytes = [System.Text.Encoding]::UTF8.GetBytes($stringBuilder.ToString())
            $folderHashBytes = $sha256.ComputeHash($combinedBytes)
            $folderHash = [BitConverter]::ToString($folderHashBytes) -replace '-', ''

            Write-Verbose "Folder hash computed from $fileCount files: $folderHash"

            # Write hash to file
            $hashFilePath = Join-Path -Path $basePath -ChildPath 'folderhash.txt'
            try {
                [System.IO.File]::WriteAllText($hashFilePath, $folderHash, [System.Text.UTF8Encoding]::new($false))
                Write-Verbose "Hash written to: $hashFilePath"
            }
            catch {
                Write-Warning "Failed to write hash file '$hashFilePath': $($_.Exception.Message)"
            }

            return $folderHash
        }
        catch {
            Write-Error "Error computing folder hash: $($_.Exception.Message)"
            return $null
        }
        finally {
            if ($stringBuilder) {
                $null = $stringBuilder.Clear()
            }
        }
    }

    end {
        if ($sha256) {
            $sha256.Dispose()
        }
    }
}
