[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9-]{1,64}$')]
    [string]$SkillName,

    [ValidateSet('Codex', 'WorkBuddy', 'ZCode', 'Trae', 'TraeCN')]
    [string]$SourceApp = 'Codex',

    [string]$TargetApps = 'Codex,WorkBuddy,ZCode',

    [string]$UserRoot,

    [string]$SharedRoot
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($UserRoot)) {
    $UserRoot = [Environment]::GetFolderPath('UserProfile')
}

if ([string]::IsNullOrWhiteSpace($SharedRoot)) {
    $SharedRoot = Join-Path $UserRoot '.shared-skills'
}

$appRoots = [ordered]@{
    Codex = Join-Path $UserRoot '.codex\skills'
    WorkBuddy = Join-Path $UserRoot '.workbuddy\skills'
    ZCode = Join-Path $UserRoot '.zcode\skills'
    Trae = Join-Path $UserRoot '.trae\skills'
    TraeCN = Join-Path $UserRoot '.trae-cn\skills'
}

$supportedApps = @('Codex', 'WorkBuddy', 'ZCode', 'Trae', 'TraeCN')
$requestedApps = @(
    $TargetApps -split ',' |
        ForEach-Object { $_.Trim() } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
)

foreach ($app in $requestedApps) {
    if ($app -notin $supportedApps) {
        throw "Unsupported target app '$app'. Supported values: $($supportedApps -join ', ')"
    }
}

$selectedApps = @($requestedApps + $SourceApp | Select-Object -Unique)
$sharedPath = Join-Path $SharedRoot $SkillName
$sourcePath = Join-Path $appRoots[$SourceApp] $SkillName

function Get-PathState {
    param([Parameter(Mandatory = $true)][string]$LiteralPath)

    try {
        $item = Get-Item -Force -LiteralPath $LiteralPath -ErrorAction Stop
    }
    catch [System.Management.Automation.ItemNotFoundException] {
        return [pscustomobject]@{
            Path = $LiteralPath
            Exists = $false
            LinkType = $null
            Target = $null
        }
    }

    return [pscustomobject]@{
        Path = $item.FullName
        Exists = $true
        LinkType = $item.LinkType
        Target = ($item.Target -join ';')
    }
}

$sharedState = Get-PathState -LiteralPath $sharedPath
$targetStates = [ordered]@{}

foreach ($app in $selectedApps) {
    $path = Join-Path $appRoots[$app] $SkillName
    $targetStates[$app] = Get-PathState -LiteralPath $path
}

if ($sharedState.Exists) {
    if ($sharedState.LinkType) {
        throw "Shared target must be a physical directory, not $($sharedState.LinkType): $sharedPath"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $sharedPath 'SKILL.md') -PathType Leaf)) {
        throw "Shared target does not contain SKILL.md: $sharedPath"
    }

    foreach ($app in $selectedApps) {
        $state = $targetStates[$app]
        if ($state.Exists -and
            ($state.LinkType -ne 'Junction' -or $state.Target -ne $sharedPath)) {
            throw "Conflicting path for ${app}: $($state.Path). Compare and back it up before sharing."
        }
    }
}
else {
    $sourceState = $targetStates[$SourceApp]
    if (-not $sourceState.Exists) {
        throw "Source skill directory does not exist: $sourcePath"
    }
    if ($sourceState.LinkType) {
        throw "Source is already a link ($($sourceState.LinkType)): $sourcePath"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $sourcePath 'SKILL.md') -PathType Leaf)) {
        throw "Source does not contain SKILL.md: $sourcePath"
    }

    foreach ($app in $selectedApps) {
        if ($app -eq $SourceApp) {
            continue
        }
        $state = $targetStates[$app]
        if ($state.Exists) {
            throw "Conflicting path for ${app}: $($state.Path). Compare and back it up before sharing."
        }
    }
}

$missingApps = @(
    foreach ($app in $selectedApps) {
        if (-not $targetStates[$app].Exists) {
            $app
        }
    }
)

if ($sharedState.Exists -and $missingApps.Count -eq 0) {
    Write-Output "Already shared: $sharedPath"
    foreach ($app in $selectedApps) {
        $targetStates[$app]
    }
    return
}

$action = if ($sharedState.Exists) {
    "Create missing Junctions for: $($missingApps -join ', ')"
}
else {
    "Move '$sourcePath' to '$sharedPath' and create Junctions for: $($selectedApps -join ', ')"
}

if (-not $PSCmdlet.ShouldProcess($sharedPath, $action)) {
    return
}

New-Item -ItemType Directory -Path $SharedRoot -Force | Out-Null
foreach ($app in $selectedApps) {
    New-Item -ItemType Directory -Path $appRoots[$app] -Force | Out-Null
}

$sourceMoved = $false
$createdLinks = [System.Collections.Generic.List[string]]::new()

try {
    if (-not $sharedState.Exists) {
        Move-Item -LiteralPath $sourcePath -Destination $sharedPath
        $sourceMoved = $true
        $missingApps = $selectedApps
    }

    foreach ($app in $missingApps) {
        $linkPath = Join-Path $appRoots[$app] $SkillName
        New-Item -ItemType Junction -Path $linkPath -Target $sharedPath | Out-Null
        $createdLinks.Add($linkPath)
    }
}
catch {
    foreach ($linkPath in $createdLinks) {
        if ((Get-PathState -LiteralPath $linkPath).Exists) {
            Remove-Item -LiteralPath $linkPath -Force -ErrorAction SilentlyContinue
        }
    }

    if ($sourceMoved -and (Get-PathState -LiteralPath $sharedPath).Exists -and
        -not (Get-PathState -LiteralPath $sourcePath).Exists) {
        Move-Item -LiteralPath $sharedPath -Destination $sourcePath
    }

    throw
}

$results = @(
    foreach ($app in $selectedApps) {
        $path = Join-Path $appRoots[$app] $SkillName
        $state = Get-PathState -LiteralPath $path

        if ($state.LinkType -ne 'Junction' -or $state.Target -ne $sharedPath) {
            throw "Verification failed for ${app}: $path"
        }
        if (-not (Test-Path -LiteralPath (Join-Path $path 'SKILL.md') -PathType Leaf)) {
            throw "Verification failed: SKILL.md is not visible through ${app}: $path"
        }

        [pscustomobject]@{
            App = $app
            Path = $state.Path
            LinkType = $state.LinkType
            Target = $state.Target
        }
    }
)

Write-Output "Shared skill ready: $sharedPath"
$results
