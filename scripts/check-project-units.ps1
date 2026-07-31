# Checks that repository .pas units are registered in QuickCorner.dpr and QuickCorner.dproj.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$ExcludedTopLevelDirs = @(
    '.git',
    '__history',
    '__recovery',
    'Android',
    'Android64',
    'iOSDevice64',
    'iOSSimARM64',
    'OSX32',
    'OSX64',
    'OSXARM64',
    'Win32',
    'Win64'
)

function Convert-ToRepoPath([string]$Path) {
    $FullPath = [System.IO.Path]::GetFullPath($Path)
    $RootPath = [System.IO.Path]::GetFullPath($Root)
    if (-not $RootPath.EndsWith([System.IO.Path]::DirectorySeparatorChar)) {
        $RootPath += [System.IO.Path]::DirectorySeparatorChar
    }
    return $FullPath.Substring($RootPath.Length).Replace('/', '\')
}

function Get-RegisteredDprUnits([string]$Path) {
    $Text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    [regex]::Matches($Text, "in\s+'([^']+\.pas)'", [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) |
        ForEach-Object { $_.Groups[1].Value.Replace('/', '\') }
}

function Get-RegisteredDprojUnits([string]$Path) {
    $Text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    [regex]::Matches($Text, '<DCCReference\s+Include="([^"]+\.pas)"', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) |
        ForEach-Object { $_.Groups[1].Value.Replace('/', '\') }
}

function New-PathSet([string[]]$Paths) {
    $Set = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($Path in $Paths) {
        [void]$Set.Add($Path)
    }
    return $Set
}

$SourceUnits = @(
    Get-ChildItem -LiteralPath $Root -Recurse -File -Filter '*.pas' |
        ForEach-Object { Convert-ToRepoPath $_.FullName } |
        Where-Object {
            $TopLevel = ($_ -split '\\', 2)[0]
            $ExcludedTopLevelDirs -notcontains $TopLevel
        } |
        Sort-Object -Unique
)

$DprPath = Join-Path $Root 'QuickCorner.dpr'
$DprojPath = Join-Path $Root 'QuickCorner.dproj'
$DprUnits = @(Get-RegisteredDprUnits $DprPath | Sort-Object -Unique)
$DprojUnits = @(Get-RegisteredDprojUnits $DprojPath | Sort-Object -Unique)

$SourceSet = New-PathSet $SourceUnits
$DprSet = New-PathSet $DprUnits
$DprojSet = New-PathSet $DprojUnits

$MissingInDpr = @($SourceUnits | Where-Object { -not $DprSet.Contains($_) })
$MissingInDproj = @($SourceUnits | Where-Object { -not $DprojSet.Contains($_) })
$DprMissingFiles = @($DprUnits | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root $_)) })
$DprojMissingFiles = @($DprojUnits | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root $_)) })
$DprUnknown = @($DprUnits | Where-Object { -not $SourceSet.Contains($_) })
$DprojUnknown = @($DprojUnits | Where-Object { -not $SourceSet.Contains($_) })

$Failed = $false
function Write-Problem([string]$Title, [string[]]$Items) {
    if ($Items.Count -eq 0) {
        return
    }
    $script:Failed = $true
    Write-Host "[ERROR] $Title"
    foreach ($Item in $Items) {
        Write-Host "  - $Item"
    }
}

Write-Problem 'Source .pas files missing from QuickCorner.dpr:' $MissingInDpr
Write-Problem 'Source .pas files missing from QuickCorner.dproj:' $MissingInDproj
Write-Problem 'QuickCorner.dpr references missing .pas files:' $DprMissingFiles
Write-Problem 'QuickCorner.dproj references missing .pas files:' $DprojMissingFiles
Write-Problem 'QuickCorner.dpr has unknown source references:' $DprUnknown
Write-Problem 'QuickCorner.dproj has unknown source references:' $DprojUnknown

if ($Failed) {
    exit 1
}

Write-Host "[OK] $($SourceUnits.Count) Pascal units are registered consistently."
