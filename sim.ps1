# sim.ps1 - Page replacement simulator (FIFO, LRU, OPT) + Belady check
# Usage: .\sim.ps1 -Algo FIFO -Frames 3 -Ref 0,2,1,6,4,0,1,0,3,1,2,1,5,0,2
#        .\sim.ps1 -Algo All  -Frames 3 -Ref 0,2,1,6,4,0,1,0,3,1,2,1,5,0,2 -Quiet
#        .\sim.ps1 -Belady -Ref 0,2,1,6,4,0,1,0,3,1,2,1,5,0,2
param(
    [string]$Algo = "All",
    [int]$Frames = 3,
    [string]$Ref = "",
    [switch]$Belady,
    [switch]$Quiet
)

# ---------- 1. INPUT: read and check the data ----------
function Fail($msg) {
    Write-Host "ERROR: $msg" -ForegroundColor Red
    exit 1
}

$tokens = @($Ref -split '[,\s]+' | Where-Object { $_ -ne '' })
if ($tokens.Count -eq 0) { Fail "Reference string is empty. Example: -Ref 1,2,3,1" }
foreach ($t in $tokens) {
    if ($t -notmatch '^\d+$') { Fail "Bad page number '$t'. Use non-negative whole numbers, e.g. -Ref 1,2,3" }
}
$pages = [int[]]$tokens
if ($Frames -lt 1) { Fail "-Frames must be 1 or more (you gave $Frames)." }

# ---------- 2. CALCULATION: one function simulates one algorithm ----------
# Returns the number of page faults. Prints each step if $Show is true.
function Run-Sim {
    param([string]$Name, [int]$N, [int[]]$Seq, [bool]$Show)

    $mem = New-Object System.Collections.ArrayList   # pages now in the frames
    $loadStep = @{}                                  # page -> step when it was loaded (for FIFO)
    $lastUse = @{}                                   # page -> step of last access (for LRU)
    $faults = 0

    if ($Show) {
        Write-Host ""
        Write-Host "$Name   frames = $N   reference string: $($Seq -join ' ')" -ForegroundColor Cyan
        Write-Host ("{0,-6}{1,-6}{2,-16}{3}" -f "Step", "Page", "Frames", "Result")
    }

    for ($i = 0; $i -lt $Seq.Count; $i++) {
        $page = $Seq[$i]
        $out = $null

        if ($mem.Contains($page)) {
            $result = "hit"
        }
        else {
            $faults++
            if ($mem.Count -lt $N) {
                [void]$mem.Add($page)                # there is a free frame
                $result = "fault"
            }
            else {
                # no free frame: choose a victim page
                $victim = $mem[0]
                if ($Name -eq "FIFO") {
                    foreach ($f in $mem) { if ($loadStep[$f] -lt $loadStep[$victim]) { $victim = $f } }
                }
                elseif ($Name -eq "LRU") {
                    foreach ($f in $mem) { if ($lastUse[$f] -lt $lastUse[$victim]) { $victim = $f } }
                }
                else {   # OPT: the page whose next use is farthest in the future
                    $farthest = -1
                    foreach ($f in $mem) {
                        $next = [int]::MaxValue          # never used again
                        for ($j = $i + 1; $j -lt $Seq.Count; $j++) {
                            if ($Seq[$j] -eq $f) { $next = $j; break }
                        }
                        if ($next -gt $farthest) { $farthest = $next; $victim = $f }
                    }
                }
                $mem[$mem.IndexOf($victim)] = $page
                $out = $victim
                $result = "fault, out $victim"
            }
            $loadStep[$page] = $i
        }
        $lastUse[$page] = $i

        if ($Show) {
            $color = "Green"
            if ($result -ne "hit") { $color = "Yellow" }
            Write-Host ("{0,-6}{1,-6}{2,-16}{3}" -f ($i + 1), $page, ($mem -join ' '), $result) -ForegroundColor $color
        }
    }

    if ($Show) {
        $rate = [math]::Round(100.0 * $faults / $Seq.Count, 1)
        Write-Host "Page faults: $faults of $($Seq.Count) references   (fault rate $rate %)"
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
        $f = Run-Sim -Name "FIFO" -N $n -Seq $pages -Show $false
        $note = ""
        if ($prev -ge 0 -and $f -gt $prev) { $note = "   <-- more frames, MORE faults (anomaly)"; $anomaly = $true }
        Write-Host ("{0,-8}{1}{2}" -f $n, $f, $note)
        $prev = $f
    }
    if ($anomaly) { Write-Host "Belady's anomaly found." -ForegroundColor Red }
    else { Write-Host "No anomaly for this reference string (faults never go up)." }
    exit 0
}

$algoUp = $Algo.ToUpper()
$list = @()
if ($algoUp -eq "ALL") { $list = @("FIFO", "LRU", "OPT") }
elseif (@("FIFO", "LRU", "OPT") -contains $algoUp) { $list = @($algoUp) }
else { Fail "Unknown algorithm '$Algo'. Use FIFO, LRU, OPT or All." }

$results = @{}
foreach ($a in $list) {
    $results[$a] = Run-Sim -Name $a -N $Frames -Seq $pages -Show (-not $Quiet)
}

if ($list.Count -gt 1) {
    Write-Host ""
    Write-Host "COMPARISON (frames = $Frames)" -ForegroundColor Cyan
    foreach ($a in $list) { Write-Host ("{0,-6}{1} page faults" -f $a, $results[$a]) }
}
