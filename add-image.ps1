<#
.SYNOPSIS
    Stages, commits, pushes a single image in this repo and outputs its raw GitHub URL.
#>
[CmdletBinding(DefaultParameterSetName = 'ByFile')]
param(
    [Parameter(ParameterSetName = 'ByFile', Position = 0)]
    [string]$Image,

    [Parameter(ParameterSetName = 'Latest', Mandatory = $true)]
    [switch]$Latest,

    [Parameter(ParameterSetName = 'ByFile', Position = 1)]
    [Parameter(ParameterSetName = 'Latest', Position = 0)]
    [string]$Message,

    [switch]$NoClipboard,
    [switch]$NoPause
)

$ErrorActionPreference = 'Stop'
$isInteractive = [string]::IsNullOrWhiteSpace($Message)

function Get-NewestImage {
    param([Parameter(Mandatory = $true)][string]$DirectoryPath)

    $extensions = @('.jpg', '.jpeg', '.png', '.gif', '.webp')
    return Get-ChildItem -LiteralPath $DirectoryPath -File |
        Where-Object { $extensions -contains $_.Extension.ToLowerInvariant() } |
        Sort-Object -Property LastWriteTime -Descending |
        Select-Object -First 1
}

function Resolve-RepoImagePath {
    param(
        [Parameter(Mandatory = $true)][string]$InputPath,
        [Parameter(Mandatory = $true)][string]$RepoRoot
    )

    $cleaned = $InputPath.Trim().Trim('"')
    if ([string]::IsNullOrWhiteSpace($cleaned)) {
        throw 'No image path was provided.'
    }

    $candidate = $null
    if (Test-Path -LiteralPath $cleaned -PathType Leaf) {
        $candidate = $cleaned
    } else {
        $joined = Join-Path -Path $RepoRoot -ChildPath $cleaned
        if (Test-Path -LiteralPath $joined -PathType Leaf) {
            $candidate = $joined
        }
    }

    if ($null -eq $candidate) {
        throw "Image file not found: $cleaned"
    }

    $fullPath = [System.IO.Path]::GetFullPath((Resolve-Path -LiteralPath $candidate).ProviderPath)
    $normalizedRoot = [System.IO.Path]::GetFullPath($RepoRoot).TrimEnd('\', '/')
    $rootWithSep = $normalizedRoot + [System.IO.Path]::DirectorySeparatorChar

    if (-not $fullPath.StartsWith($rootWithSep, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Image must be inside '$normalizedRoot': $fullPath"
    }

    $relPath = $fullPath.Substring($rootWithSep.Length).Replace('\', '/')
    if ($relPath.StartsWith('.git/', [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to track a path inside .git: $relPath"
    }

    return $relPath
}

function Get-GitHubRawBaseInfo {
    param([Parameter(Mandatory = $true)][string]$RemoteUrl)

    if ($RemoteUrl -match '^(?:https?://github\.com/|git@github\.com:|ssh://git@github\.com/)([^/]+)/([^/]+?)(?:\.git)?/?$') {
        return @{
            Owner = $Matches[1]
            Repo  = $Matches[2]
        }
    }

    throw "Unsupported GitHub origin remote URL: $RemoteUrl"
}

Push-Location -LiteralPath $PSScriptRoot
try {
    if ($Latest) {
        $newest = Get-NewestImage -DirectoryPath $PSScriptRoot
        if ($null -eq $newest) {
            throw "No image files found in '$PSScriptRoot'."
        }
        $Image = $newest.Name
        Write-Host "Selected newest image: $Image"
    } elseif ([string]::IsNullOrWhiteSpace($Image)) {
        $newest = Get-NewestImage -DirectoryPath $PSScriptRoot
        if ($null -eq $newest) {
            $Image = Read-Host 'No images found in root. Enter relative path to image'
        } else {
            $promptChoice = Read-Host "Press Enter to use newest image '$($newest.Name)' or type a filename"
            if ([string]::IsNullOrWhiteSpace($promptChoice)) {
                $Image = $newest.Name
            } else {
                $Image = $promptChoice
            }
        }
    }

    $relPath = Resolve-RepoImagePath -InputPath $Image -RepoRoot $PSScriptRoot

    if ([string]::IsNullOrWhiteSpace($Message)) {
        $inputMsg = Read-Host "Commit message (leave blank for 'Add $relPath')"
        if ([string]::IsNullOrWhiteSpace($inputMsg)) {
            $Message = "Add $relPath"
        } else {
            $Message = $inputMsg.Trim()
        }
    }

    git add -f -- $relPath
    if ($LASTEXITCODE -ne 0) {
        throw "git add failed for '$relPath' (exit code $LASTEXITCODE)."
    }

    git diff --cached --quiet -- $relPath
    $diffExit = $LASTEXITCODE
    if ($diffExit -eq 1) {
        git commit -m $Message -- $relPath
        if ($LASTEXITCODE -ne 0) {
            throw "git commit failed (exit code $LASTEXITCODE)."
        }
    } elseif ($diffExit -eq 0) {
        Write-Host "Image '$relPath' is already committed and unchanged."
    } else {
        throw "git diff --cached failed (exit code $diffExit)."
    }

    $branch = (git rev-parse --abbrev-ref HEAD)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($branch)) {
        throw "Could not determine current Git branch."
    }
    $branch = $branch.Trim()

    git push -u origin $branch
    if ($LASTEXITCODE -ne 0) {
        throw "git push failed (exit code $LASTEXITCODE)."
    }

    $remoteUrl = (git remote get-url origin)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($remoteUrl)) {
        throw "Could not read Git remote 'origin'."
    }
    $ghInfo = Get-GitHubRawBaseInfo -RemoteUrl $remoteUrl.Trim()

    $encodedSegments = $relPath.Split('/') | ForEach-Object { [System.Uri]::EscapeDataString($_) }
    $encodedPath = $encodedSegments -join '/'
    $rawUrl = "https://raw.githubusercontent.com/$($ghInfo.Owner)/$($ghInfo.Repo)/$branch/$encodedPath"

    $copied = $false
    if (-not $NoClipboard) {
        try {
            Set-Clipboard -Value $rawUrl
            $copied = $true
        } catch {
            $copied = $false
        }
    }

    Write-Host ''
    Write-Host 'Direct Warframe forum URL:' -ForegroundColor Green
    Write-Host $rawUrl -ForegroundColor Cyan
    if (-not $NoClipboard) {
        if ($copied) {
            Write-Host '(Copied to clipboard)' -ForegroundColor DarkGray
        } else {
            Write-Host '(Could not copy to clipboard automatically)' -ForegroundColor Yellow
        }
    }

    if ($isInteractive -and -not $NoPause) {
        Read-Host 'Press Enter to close' | Out-Null
    }
} catch {
    Write-Host ("Error: " + $_.Exception.Message) -ForegroundColor Red
    if ($isInteractive -and -not $NoPause) {
        Read-Host 'Press Enter to close' | Out-Null
    }
    exit 1
} finally {
    Pop-Location
}
