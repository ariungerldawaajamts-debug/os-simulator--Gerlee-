[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ReferencePath
)

$reference = (Resolve-Path -LiteralPath $ReferencePath -ErrorAction Stop).Path
$simulator = Join-Path $PSScriptRoot 'sim.ps1'
$variant = @(0,2,1,6,4,0,1,0,3,1,2,1,5,0,2)
$belady = @(1,2,3,4,1,2,5,1,2,3,4,5)
$lru = @(1,2,3,1,4,1,5,1,6,1,7,1)

function Get-Result([string]$ScriptPath, [hashtable]$Options, [bool]$Anomaly) {
    $lines = @(& $ScriptPath @Options 6>&1 | ForEach-Object { $_.ToString() })
    if ($Anomaly) {
        return @($lines | ForEach-Object { if ($_ -match '^\s*\d+\s+(\d+)\b') { $Matches[1] } }) -join ','
    }
    return @($lines | ForEach-Object {
        if ($_ -match '^(FIFO|LRU|OPT)\s+(\d+)\s+page faults$') { $Matches[2] }
    }) -join ','
}

$cases = @(
    @{Name='Variant 9 / 4 frames'; Ours=@{Algo='All'; Quiet=$true; Frames=4; Ref=$variant}; Expected='11,10,7'},
    @{Name='Belady / FIFO 1-6'; Ours=@{Belady=$true; Ref=$belady}; Expected='12,12,9,10,5,5'},
    @{Name='LRU advantage / 3 frames'; Ours=@{Algo='All'; Quiet=$true; Frames=3; Ref=$lru}; Expected='9,7,7'},
    @{Name='Live demo / 3 frames'; Ours=@{Algo='All'; Quiet=$true; Frames=3; Ref=$variant}; Expected='11,12,8'}
)

foreach ($case in $cases) {
    $actual = Get-Result $simulator $case.Ours ([bool]$case.Ours.Belady)
    $official = Get-Result $reference $case.Ours ([bool]$case.Ours.Belady)
    if ($actual -ne $official -or $actual -ne $case.Expected) {
        throw "FAIL $($case.Name): simulator=$actual official=$official expected=$($case.Expected)"
    }
    Write-Host "PASS $($case.Name): simulator = pagerep.ps1 = $actual"
}

$detail = & $simulator -Algo FIFO -Frames 3 -Ref 1,2,3,1,4 6>&1 | ForEach-Object { $_.ToString() }
if (-not ($detail -match 'F0\s+F1\s+F2') -or -not ($detail -match '^\s*5\s+4\s+4\s+2\s+3\s+fault, out 1$')) {
    throw 'FAIL frame-by-frame output'
}
Write-Host 'PASS frame-by-frame output'

$badInputs = @(
    @{Ref=''},
    @{Ref=@()},
    @{Ref='1,-2,3'},
    @{Ref='1,A,3'},
    @{Ref='1,,3'},
    @{Ref='1,2'; Frames='0'},
    @{Ref='1,2'; Frames='abc'},
    @{Ref='1,2'; Algo='XYZ'}
)
foreach ($options in $badInputs) {
    $output = & $simulator @options 6>&1 | ForEach-Object { $_.ToString() }
    if ($LASTEXITCODE -ne 1 -or -not ($output -match '^ERROR:')) { throw 'FAIL input validation' }
}
Write-Host "PASS $($badInputs.Count) invalid inputs rejected"
$null = & $simulator -Ref 0 -Algo FIFO -Frames 1 -Quiet
exit 0
