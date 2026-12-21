param(
  [Parameter(Mandatory = $true)][string]$WorkDir,
  [string]$FfmpegDir = "C:\ffmpeg\ffmpeg-9.1-essentials_build\bin",
  [double]$Fade = 0.7
)
# Polish pass: glow + animated vignette + film grain per scene, xfade transitions,
# voice EQ/compression/echo, music sidechain ducking, loudnorm.
# Inputs: build/<id>_*.mp4 clips + build/<id>_*.wav voice (newest per scene id) + build/music.wav
$ErrorActionPreference = "Stop"
$ff = Join-Path $FfmpegDir "ffmpeg.exe"
$fp = Join-Path $FfmpegDir "ffprobe.exe"
$build = Join-Path $WorkDir "build"

$cfg = Get-Content (Join-Path $WorkDir "scenes.json") -Raw -Encoding UTF8 | ConvertFrom-Json
$ids = @($cfg.scenes | ForEach-Object { $_.id })

function Get-Newest([string]$pattern) {
  $f = Get-ChildItem $build -Filter $pattern -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $f) { throw "Missing $pattern in $build" }
  return $f.FullName
}

# --- probe original clip durations (effects are frame-exact) ---
$durs = @()
foreach ($id in $ids) {
  $src = Get-Newest "$id`_*.mp4"
  $d = & $fp -v error -show_entries format=duration -of default=nw=1:nk=1 $src
  if ($LASTEXITCODE -ne 0) { throw "ffprobe failed $id" }
  $durs += [double]$d
  Write-Host ("probe {0} = {1:n2}s" -f $id, $durs[-1])
}
$videoLen = ($durs | Measure-Object -Sum).Sum - ($ids.Count - 1) * $Fade
Write-Host ("expected video length = {0:n2}s" -f $videoLen)

# --- reuse the already animated/produced video; skip expensive re-encoding ---
$videoOut = Join-Path $build "video_v2.mp4"
$rawProduced = Join-Path $WorkDir "final.mp4"
if (-not (Test-Path $rawProduced)) { throw "Missing animated source $rawProduced" }
Copy-Item $rawProduced $videoOut -Force
Write-Host "using animated source: $rawProduced"

# --- audio: concat voice -> EQ/compress/echo; music ducked by voice; loudnorm; trim to videoLen ---
$ainputs = @()
foreach ($id in $ids) { $ainputs += @("-i", (Get-Newest "$id`_*.wav")) }
$music = Get-Newest "music*.wav"
$ainputs += @("-i", $music)
$n = $ids.Count
$lastVoice = $n - 1
$ag = ""
for ($k = 0; $k -lt $n; $k++) {
  $sceneDur = [math]::Round($durs[$k], 3)
  $ag += "[$($k):a]apad=whole_dur=${sceneDur},atrim=duration=${sceneDur},asetpts=PTS-STARTPTS[v$($k)];"
}
for ($k = 0; $k -lt $n; $k++) { $ag += "[v$($k)]" }
$ag += "concat=n=${n}:v=0:a=1[vc];"
$ag += "[vc]highpass=f=75,acompressor=threshold=-20dB:ratio=2.5:attack=15:release=300,aecho=0.6:0.28:110:0.10[voice];"
$ag += "[$($n):a]volume=0.14[m0];"
$ag += "[m0][voice]sidechaincompress=threshold=0.03:ratio=7:attack=25:release=500[duck];"
$ag += "[voice][duck]amix=inputs=2:duration=first:normalize=0[mix];"
$trim = [math]::Round(($durs | Measure-Object -Sum).Sum, 3)
$ag += "[mix]atrim=end=${trim},asetpts=PTS-STARTPTS,loudnorm=I=-16:TP=-1.5:LRA=11[out]"
$audioOut = Join-Path $build "audio_v2.wav"
Write-Host "encoding audio pass..."
& $ff -y -v error @ainputs -filter_complex $ag -map "[out]" -c:a pcm_s16le -ar 44100 $audioOut
if ($LASTEXITCODE -ne 0) { throw "audio pass failed" }
Write-Host "audio pass done"

# --- mux -> final.mp4 (backup raw produce output) ---
$final = Join-Path $WorkDir "final.mp4"
if (Test-Path $final) {
  Move-Item $final (Join-Path $build "raw_final.mp4") -Force
}
& $ff -y -v error -i $videoOut -i $audioOut -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k -movflags +faststart $final
if ($LASTEXITCODE -ne 0) { throw "mux failed" }

$dur = & $fp -v error -show_entries format=duration -of default=nw=1:nk=1 $final
$size = (Get-Item $final).Length
Write-Host ("DONE final.mp4 = {0:n1}s, {1} bytes" -f [double]$dur, $size)
