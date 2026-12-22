# Rebuild all Perpetuity cues or one named sound, e.g. .\motifs.ps1 -Cue death.
# Every note is a MIDI pitch, onset (ms), relative level and decay time (ms).
param([string]$Cue)
$ErrorActionPreference = 'Stop'
$folder = Join-Path $PSScriptRoot 'InPerpetuityAudio'
[void][System.IO.Directory]::CreateDirectory($folder)
$rate = 32000
$turn = 2 * [Math]::PI
$score = [ordered]@{
    menu      = @( 285, .150, @(@(69,0,.78,53),  @(76,58,.58,62)))
    contract  = @( 660, .195, @(@(69,0,.66,86),  @(76,77,.72,90),  @(78,194,.86,112)))
    promotion = @( 795, .195, @(@(62,0,.65,106), @(69,90,.71,111), @(73,166,.65,96),  @(78,253,.8,128)))
    death     = @( 130, .285, @())
    betrayal  = @( 625, .177, @(@(70,0,.77,107), @(64,107,.67,92), @(63,186,.6,99)))
    revenge   = @( 660, .183, @(@(57,0,.9,88),   @(57,102,.68,75), @(62,210,.94,119), @(69,221,.32,136)))
    event     = @( 470, .161, @(@(62,0,.8,75),   @(69,89,.67,86)))
}

if ($Cue -and !$score.Contains($Cue)) { throw "Unknown sound $Cue" }
foreach ($name in $score.Keys) {
    if ($Cue -and $Cue -ne $name) { continue }
    $duration, $peak, $notes = $score[$name]
    $size = [int]($duration * $rate / 1000)
    $dry = [double[]]::new($size)
    $mix = [double[]]::new($size)
    if ($name -eq 'death') {
        # A single spring latch. The key hits the stop, the catch snaps
        # shut 11 ms later and the small housing rings very briefly.
        $seed = 427
        $low = 0.0
        for ($i = 0; $i -lt $size; $i++) {
            $t = $i / [double]$rate
            $ms = $t * 1000
            $seed = ($seed * 16807L) % 2147483647L
            $noise = $seed / 1073741824.0 - 1
            $low += .58 * ($noise - $low)
            $strike = (1 - [Math]::Exp(-$ms / .18)) * [Math]::Exp(-$ms / 3.5)
            $body = [Math]::Sin($turn * (245 * $t + .52 * (1 - [Math]::Exp(-$ms / 3))))
            $dry[$i] = .72 * $body * [Math]::Exp(-$ms / 9)
            $dry[$i] += $strike * (.66 * $low + .55 * [Math]::Sin($turn * 1490 * $t))
            if ($ms -lt 11) { continue }
            $u = $t - .011
            $hit = 1 - [Math]::Exp(-$u / .00026)
            $snap = (.75 * $low + .43 * [Math]::Sin($turn * 3145 * $u)) * [Math]::Exp(-$u / .003)
            $lift = [Math]::Sin($turn * (880 * $u - .78 * (1 - [Math]::Exp(-$u / .004))))
            $snap += .56 * $lift * [Math]::Exp(-$u / .014)
            $snap += .26 * [Math]::Sin($turn * 1320 * $u) * [Math]::Exp(-$u / .010)
            $dry[$i] += $hit * $snap
        }
    }
    foreach ($note in $notes) {
        $pitch, $onset, $gain, $decay = $note
        $start = [int]($rate * $onset / 1000)
        $omega = $turn * 440 * [Math]::Pow(2, ($pitch - 69) / 12) / $rate
        for ($i = $start; $i -lt $size; $i++) {
            $ms = ($i - $start) * 1000.0 / $rate
            $phase = ($i - $start) * $omega
            $strike = [Math]::Exp(-$ms / 16)
            $tail = [Math]::Exp(-$ms / $decay)
            $attack = 1.0 - [Math]::Exp(-$ms / 3)
            # Rounded mallet and a quiet, slightly inharmonic glass edge.
            $bell = [Math]::Sin($phase + .32 * $strike * [Math]::Sin(2.018 * $phase))
            $bell += .21 * $tail * [Math]::Sin($phase * 2.003)
            $bell += .13 * $tail * $tail * [Math]::Sin($phase * 3.021)
            $bell += .102 * $strike * [Math]::Sin($phase * 4.17)
            $dry[$i] += $gain * $attack * $tail * $bell
        }
    }
    $max = 0.0
    for ($i = 0; $i -lt $size; $i++) {
        $value = $dry[$i]
        if ($name -ne 'death') {
            if ($i -ge 901) { $value += .074 * $dry[$i - 901] }
            if ($i -ge 1493) { $value += .043 * $dry[$i - 1493] }
        }
        $fade = [Math]::Min(1, ($size - 1 - $i) / (.056 * $rate))
        $mix[$i] = $value * .5 * (1.0 - [Math]::Cos([Math]::PI * $fade))
        $max = [Math]::Max($max,[Math]::Abs($mix[$i]))
    }
    $path = Join-Path $folder ($name + '.wav')
    $writer = [System.IO.BinaryWriter]::new([System.IO.File]::Create($path))
    try {
        $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF'))
        $writer.Write([int](36 + 2 * $size))
        $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt '))
        $writer.Write([int]16)
        $writer.Write([int16]1)
        $writer.Write([int16]1)
        $writer.Write([int]$rate)
        $writer.Write([int](2 * $rate))
        $writer.Write([int16]2)
        $writer.Write([int16]16)
        $writer.Write([Text.Encoding]::ASCII.GetBytes('data'))
        $writer.Write([int](2 * $size))
        foreach ($sample in $mix) { $writer.Write([int16]($sample * 32767 * $peak / $max)) }
    } finally {
        $writer.Dispose()
    }
    Write-Output ("{0}  {1} ms  {2:N1} dBFS peak" -f $name, $duration, (20 * [Math]::Log10($peak)))
}
