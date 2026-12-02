$out = "E:\Projeto-AguaIOS\BznWater\Resources\BznDrop.wav"
$rate = 44100
$duration = 0.75
$samples = [int]($rate * $duration)
$dataSize = $samples * 2
$stream = New-Object System.IO.MemoryStream
$w = New-Object System.IO.BinaryWriter($stream)

# RIFF header, PCM 16-bit mono
$w.Write([char[]]"RIFF")
$w.Write([int](36 + $dataSize))
$w.Write([char[]]"WAVE")
$w.Write([char[]]"fmt ")
$w.Write([int]16)
$w.Write([int16]1)
$w.Write([int16]1)
$w.Write([int]$rate)
$w.Write([int]($rate * 2))
$w.Write([int16]2)
$w.Write([int16]16)
$w.Write([char[]]"data")
$w.Write([int]$dataSize)

for ($i = 0; $i -lt $samples; $i++) {
    $t = $i / $rate
    $plop = [math]::Sin(2 * [math]::PI * (1150 - 620 * [math]::Min(1, $t * 6)) * $t) * [math]::Exp(-7.0 * $t)
    $chime = [math]::Sin(2 * [math]::PI * 1760 * $t) * [math]::Exp(-10.0 * $t)
    $air = [math]::Sin(2 * [math]::PI * 440 * $t) * [math]::Exp(-4.5 * $t)
    $attack = [math]::Min(1, $t * 220)
    $v = (0.42 * $plop + 0.22 * $chime + 0.12 * $air) * $attack
    $v = [math]::Max(-0.98, [math]::Min(0.98, $v))
    $w.Write([int16]($v * 32000))
}
$w.Flush()
[System.IO.File]::WriteAllBytes($out, $stream.ToArray())
$w.Close()
Write-Output "saved $out ($dataSize bytes of PCM)"
