# sim.ps1 - Page replacement simulator (FIFO, LRU, OPT) + Belady check
# Usage: .\sim.ps1 -Algo FIFO -Frames 3 -Ref 0,2,1,6,4,0,1,0,3,1,2,1,5,0,2
#        .\sim.ps1 -Algo All  -Frames 3 -Ref 0,2,1,6,4,0,1,0,3,1,2,1,5,0,2 -Quiet
#        .\sim.ps1 -Belady -Ref 0,2,1,6,4,0,1,0,3,1,2,1,5,0,2
param(
    [string]$Algo = "All",
    [string]$Frames = "3",
    [AllowEmptyCollection()]
    [AllowEmptyString()]
    [string[]]$Ref = @(),
    [switch]$Belady,
    [switch]$Quiet
)

# ---------- 1. INPUT: read and check the data ----------
function Fail($msg) {
    Write-Host "ERROR: $msg" -ForegroundColor Red
    exit 1
}

$inputText = $Ref -join ','
if ([string]::IsNullOrWhiteSpace($inputText)) { Fail "Reference string is empty. Example: -Ref 1,2,3,1" }
$pages = foreach ($group in $inputText.Split(',')) {
    if ([string]::IsNullOrWhiteSpace($group)) { Fail "A page number is missing between commas." }
    foreach ($token in ($group.Trim() -split '\s+')) {
        $value = 0
        if ($token -notmatch '^\d+$' -or -not [int]::TryParse($token, [ref]$value)) {
            Fail "Bad page number '$token'. Use a non-negative 32-bit integer."
        }
        $value
    }
}
$frameCount = 0
if (-not [int]::TryParse($Frames, [ref]$frameCount) -or $frameCount -lt 1) {
    Fail "-Frames must be a positive whole number."
}

$list = switch ($Algo.Trim().ToUpperInvariant()) {
    'ALL'  { 'FIFO', 'LRU', 'OPT' }
    'FIFO' { 'FIFO' }
    'LRU'  { 'LRU' }
    'OPT'  { 'OPT' }
    default { Fail "Unknown algorithm '$Algo'. Use FIFO, LRU, OPT or All." }
}

# ---------- 2. CALCULATION: one function simulates one algorithm ----------
function Find-FifoSlot([int[]]$LoadedAt) {
    $oldest = 0
    for ($slot = 1; $slot -lt $LoadedAt.Length; $slot++) {
        if ($LoadedAt[$slot] -lt $LoadedAt[$oldest]) { $oldest = $slot }
    }
    return $oldest
}

function Find-LruSlot([int[]]$UsedAt) {
    $oldest = 0
    for ($slot = 1; $slot -lt $UsedAt.Length; $slot++) {
        if ($UsedAt[$slot] -lt $UsedAt[$oldest]) { $oldest = $slot }
    }
    return $oldest
}

function Find-OptSlot([int[]]$Slots, [int[]]$Pages, [int]$Step, [int[]]$LoadedAt) {
    $chosen = 0
    $furthest = -1
    for ($slot = 0; $slot -lt $Slots.Length; $slot++) {
        $nextUse = $Pages.Length
        for ($after = $Step + 1; $after -lt $Pages.Length; $after++) {
            if ($Pages[$after] -eq $Slots[$slot]) {
                $nextUse = $after
                break
            }
        }
        if ($nextUse -gt $furthest -or ($nextUse -eq $furthest -and $LoadedAt[$slot] -lt $LoadedAt[$chosen])) {
            $furthest = $nextUse
            $chosen = $slot
        }
    }
    return $chosen
}

function Invoke-PageSimulation([string]$Policy, [int]$Capacity, [int[]]$Pages, [bool]$ShowSteps) {
    $slotCount = [Math]::Min($Capacity, [Math]::Max(12, $Pages.Length))
    $slots = [int[]](@(-1) * $slotCount)
    $loadedAt = [int[]]::new($slotCount)
    $usedAt = [int[]]::new($slotCount)
    $faults = 0
    if ($ShowSteps) {
        Write-Host ""
        Write-Host "$Policy / $Capacity frames"
        if ($slotCount -lt $Capacity) { Write-Host "Frames F$slotCount and above remain empty." }
        $headings = for ($slot = 0; $slot -lt $slotCount; $slot++) { "F$slot" }
        Write-Host ("{0,4} {1,4}  {2}  {3}" -f 'Step', 'Page', (($headings | ForEach-Object { $_.PadLeft(3) }) -join ' '), 'Result')
    }

    for ($step = 0; $step -lt $Pages.Length; $step++) {
        $page = $Pages[$step]
        $slot = [Array]::IndexOf($slots, $page)
        $result = 'hit'
        if ($slot -lt 0) {
            $faults++
            $result = 'fault'
            $slot = [Array]::IndexOf($slots, -1)
            if ($slot -lt 0) {
                $slot = switch ($Policy) {
                    'FIFO' { Find-FifoSlot $loadedAt }
                    'LRU'  { Find-LruSlot $usedAt }
                    'OPT'  { Find-OptSlot $slots $Pages $step $loadedAt }
                }
                $result = "fault, out $($slots[$slot])"
            }
            $slots[$slot] = $page
            $loadedAt[$slot] = $step
        }
        $usedAt[$slot] = $step

        if ($ShowSteps) {
            $shown = foreach ($value in $slots) {
                if ($value -lt 0) { '  .' } else { "$value".PadLeft(3) }
            }
            Write-Host ("{0,4} {1,4}  {2}  {3}" -f ($step + 1), $page, ($shown -join ' '), $result)
        }
    }
    if ($ShowSteps) {
        $rate = [Math]::Round(100.0 * $faults / $Pages.Length, 1)
        Write-Host "Page faults: $faults of $($Pages.Length) references (fault rate $rate %)"
    }
    return $faults
}

# ---------- 3. OUTPUT ----------
if ($Belady) {
    Write-Host ""
    Write-Host "BELADY CHECK (FIFO)   reference string: $($pages -join ' ')" -ForegroundColor Cyan
    Write-Host ("{0,-8}{1}" -f "Frames", "Page faults")
    $prev = -1
    $anomaly = $false
    for ($n = 1; $n -le 6; $n++) {
        $f = Invoke-PageSimulation "FIFO" $n $pages $false
        $note = ""
        if ($prev -ge 0 -and $f -gt $prev) { $note = "   <-- more frames, MORE faults (anomaly)"; $anomaly = $true }
        Write-Host ("{0,-8}{1}{2}" -f $n, $f, $note)
        $prev = $f
    }
    if ($anomaly) { Write-Host "Belady's anomaly found." -ForegroundColor Red }
    else { Write-Host "No anomaly for this reference string (faults never go up)." }
    exit 0
}

$results = @{}
foreach ($policy in $list) {
    $results[$policy] = Invoke-PageSimulation $policy $frameCount $pages (-not $Quiet)
}
Write-Host ""
Write-Host "COMPARISON (frames = $frameCount)"
foreach ($policy in $list) {
    Write-Host ("{0,-6}{1} page faults" -f $policy, $results[$policy])
}
