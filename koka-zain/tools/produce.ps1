# produce.ps1 — Arabic story video pipeline: TTS -> cards -> ffmpeg assemble
# v2: edge-tts neural voices (Egyptian ar-EG), natural human pace; gaps tuned so total ≈ original/1.25
# Usage: powershell -ExecutionPolicy Bypass -File produce.ps1 -WorkDir <video folder>
param(
    [Parameter(Mandatory=$true)][string]$WorkDir,
    [string]$FfmpegDir = "C:\ffmpeg\ffmpeg-9.1-essentials_build\bin"
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$ff = Join-Path $FfmpegDir "ffmpeg.exe"
$fp = Join-Path $FfmpegDir "ffprobe.exe"
$scenesFile = Join-Path $WorkDir "scenes.json"
$outDir = Join-Path $WorkDir "build"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$cfg = Get-Content $scenesFile -Raw -Encoding UTF8 | ConvertFrom-Json
$W = $cfg.width; $H = $cfg.height; $FPS = $cfg.fps
"Scenes: $($cfg.scenes.Count)  ${W}x${H}@$FPS"

# TTS engine: edge-tts neural voice + speech rate (scenes.json may override)
$PyExe = "$env:LOCALAPPDATA\Programs\Python\Python313\python.exe"
if (-not (Test-Path $PyExe)) { throw "Python not found at $PyExe" }
$voice = if ($cfg.voice) { [string]$cfg.voice } else { "ar-EG-SalmaNeural" }
$rate  = if ($cfg.rate)  { [string]$cfg.rate }  else { "+0%" }
$audioTag = ($voice -replace '[^A-Za-z0-9]','') + "_" + ($rate -replace '[^A-Za-z0-9]','')
"TTS: $voice @ $rate (cache tag: $audioTag)"

# ---------- helpers ----------
function Get-Duration([string]$file) {
    $d = (& $fp -v error -show_entries format=duration -of csv=p=0 $file | Out-String).Trim()
    return [double]$d
}
function Split-Text([string]$text, [int]$max = 170) {
    # split on sentence enders, keep chunks <= max chars
    $parts = [regex]::Split($text, '(?<=[.!؟…])\s+') | Where-Object { $_.Trim() -ne "" }
    $chunks = @(); $cur = ""
    foreach ($p in $parts) {
        if (($cur + " " + $p).Trim().Length -gt $max -and $cur -ne "") { $chunks += $cur.Trim(); $cur = $p }
        else { $cur = ($cur + " " + $p).Trim() }
    }
    if ($cur -ne "") { $chunks += $cur.Trim() }
    return ,$chunks
}
function Get-Tts([string]$text, [string]$outFile) {
    # write text to a UTF-8 (no BOM) file and use --file: PowerShell mangles
    # embedded double quotes when passing --text to native exes (argparse dies)
    $txtFile = "$outFile.txt"
    [System.IO.File]::WriteAllText($txtFile, $text, (New-Object System.Text.UTF8Encoding($false)))
    $err = & $PyExe -m edge_tts --voice $voice ("--rate=" + $rate) --file $txtFile --write-media $outFile 2>&1 | Out-String
    if (-not (Test-Path $outFile) -or (Get-Item $outFile).Length -lt 200) {
        throw "edge-tts failed: $err"
    }
    return (Get-Item $outFile).Length
}
function New-Card([string]$path, [string]$label, [string]$text, [string]$bgHex, [string]$accentHex, [string]$emoji) {
    Add-Type -AssemblyName System.Drawing
    $bmp = New-Object System.Drawing.Bitmap($W, $H)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = "AntiAlias"; $g.TextRenderingHint = "ClearTypeGridFit"
    $bg = [System.Drawing.ColorTranslator]::FromHtml($bgHex)
    $accent = [System.Drawing.ColorTranslator]::FromHtml($accentHex)
    # background gradient (vertical, bg -> darker)
    $dark = [System.Drawing.Color]::FromArgb(255, [Math]::Max(0,$bg.R-18), [Math]::Max(0,$bg.G-18), [Math]::Max(0,$bg.B-18))
    $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(0,0)), (New-Object System.Drawing.Point(0,$H)), $bg, $dark)
    $g.FillRectangle($brush, 0, 0, $W, $H)
    # accent bar top
    $ab = New-Object System.Drawing.SolidBrush($accent)
    $g.FillRectangle($ab, 0, 0, $W, 14)
    $ab.Dispose()
    # emoji (big, top-center)
    $emojiFont = New-Object System.Drawing.Font("Segoe UI Emoji", 130, [System.Drawing.FontStyle]::Regular)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = "Center"
    $rEmoji = New-Object System.Drawing.RectangleF(0, 50, $W, 220)
    $g.DrawString($emoji, $emojiFont, [System.Drawing.Brushes]::White, $rEmoji, $sf)
    # label
    $labelFont = New-Object System.Drawing.Font("Segoe UI", 40, [System.Drawing.FontStyle]::Bold)
    $labelBrush = New-Object System.Drawing.SolidBrush($accent)
    $labelW = [int]$W - 160
    $rLabel = New-Object System.Drawing.RectangleF(80, 300, $labelW, 90)
    $g.DrawString($label, $labelFont, $labelBrush, $rLabel, $sf)
    $labelBrush.Dispose()
    # body text (wrapped, centered) — RTL flag ONLY for Arabic (it corrupts
    # Latin line-breaking: stray period lands at start of last line)
    $bodyW = [int]$W - 280
    $rBody = New-Object System.Drawing.RectangleF(140, 430, $bodyW, 560)
    if ($text -match '[\u0600-\u06FF]') { $sf.FormatFlags = [System.Drawing.StringFormatFlags]::DirectionRightToLeft }
    # auto-shrink font (46pt down to 28pt) so long scene text is never clipped
    $fontSize = 46
    $bodyFont = New-Object System.Drawing.Font("Segoe UI", $fontSize, [System.Drawing.FontStyle]::Regular)
    while ($fontSize -gt 28) {
        $m = $g.MeasureString($text, $bodyFont, $bodyW)
        if ($m.Height -le 555) { break }
        $fontSize -= 2
        $bodyFont.Dispose()
        $bodyFont = New-Object System.Drawing.Font("Segoe UI", $fontSize, [System.Drawing.FontStyle]::Regular)
    }
    $g.DrawString($text, $bodyFont, [System.Drawing.Brushes]::White, $rBody, $sf)
    $bodyFont.Dispose()
    $g.Dispose()
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
}

# ---------- pass 1: TTS all scenes ----------
$sceneAudio = @()
foreach ($s in $cfg.scenes) {
    $chunks = Split-Text $s.text
    $chunkFiles = @()
    for ($i = 0; $i -lt $chunks.Count; $i++) {
        $cf = Join-Path $outDir "$($s.id)_c${i}_$audioTag.mp3"
        if (-not (Test-Path $cf)) {
            $len = Get-Tts $chunks[$i] $cf
            "  TTS $($s.id)[$i] = $len bytes ($($chunks[$i].Length) chars)"
            Start-Sleep -Milliseconds 400
        }
        $chunkFiles += $cf
    }
    # concat chunks + 0.35s gaps -> scene wav
    $sceneWav = Join-Path $outDir "$($s.id)_$audioTag.wav"
    if (-not (Test-Path $sceneWav)) {
        if ($chunkFiles.Count -eq 1) {
            & $ff -y -v error -i $chunkFiles[0] -ar 44100 -ac 1 $sceneWav
        } else {
            $inputs = @(); foreach ($c in $chunkFiles) { $inputs += @("-i", $c) }
            $filt = ""; $n = $chunkFiles.Count
            for ($i = 0; $i -lt $n; $i++) {
                $filt += "[$($i):a]aresample=44100,aformat=channel_layouts=mono,apad=pad_dur=0.35[a$($i)];"
            }
            for ($i = 0; $i -lt $n; $i++) { $filt += "[a$($i)]" }
            $filt += "concat=n=$($n):v=0:a=1[out]"
            & $ff -y -v error @inputs -filter_complex $filt -map "[out]" $sceneWav
        }
        if (-not (Test-Path $sceneWav)) { throw "TTS concat failed for scene $($s.id)" }
    }
    $dur = Get-Duration $sceneWav
    $sceneAudio += [pscustomobject]@{ id=$s.id; wav=$sceneWav; dur=$dur }
    "  scene $($s.id): $([math]::Round($dur,1))s"
}

# ---------- pass 2: render cards ----------
foreach ($s in $cfg.scenes) {
    $png = Join-Path $outDir "$($s.id).png"
    if (-not (Test-Path $png)) {
        New-Card $png $s.label $s.text $s.bg $s.accent $s.emoji
        "  card $($s.id) rendered"
    }
}

# ---------- pass 3: per-scene clip (Ken Burns zoom + audio) ----------
$clips = @()
foreach ($s in $cfg.scenes) {
    $png = Join-Path $outDir "$($s.id).png"
    $wav = Join-Path $outDir "$($s.id)_$audioTag.wav"
    $clip = Join-Path $outDir "$($s.id)_$audioTag.mp4"
    $dur = ($sceneAudio | Where-Object { $_.id -eq $s.id }).dur
    # pacing knobs from scenes.json: gap = music-only breathing room per scene,
    # atempo <1 slows the narration (dramatic mystery pacing)
    $gap = 5.5;   if ($null -ne $cfg.gap)    { $gap    = [double]$cfg.gap }
    $atempo = 1.0; if ($null -ne $cfg.atempo) { $atempo = [double]$cfg.atempo }
    $len = [math]::Ceiling($dur / $atempo + $gap)
    $frames = [int]($len * $FPS)
    $inc = [string]::Format([cultureinfo]::InvariantCulture, "{0:F6}", 0.07 / $frames)
    if (-not (Test-Path $clip) -or (Get-Item $clip).Length -lt 10000) {
        # single input frame -> zoompan d=N generates exactly N output frames, zoom 1.0 -> 1.07
        $zf = "zoompan=z='min(zoom+$($inc),1.07)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=$($frames):s=$($W)x$($H):fps=$($FPS),format=yuv420p"
        # atempo<1 slows narration; conditional args splat (empty array after a bare -af
        # would make ffmpeg swallow -t and treat $len as the output filename)
        $afArgs = @()
        if ($atempo -ne 1.0) { $afArgs = @("-af", "atempo=$atempo") }
        & $ff -y -v error -i $png -i $wav `
            -vf $zf @afArgs -t $len -c:v libx264 -preset medium -crf 20 `
            -c:a aac -b:a 192k -ar 44100 $clip
        if (-not (Test-Path $clip) -or (Get-Item $clip).Length -lt 10000) { throw "clip encode failed: $($s.id)" }
        "  clip $($s.id): ${len}s"
    }
    $clips += $clip
}

# ---------- pass 4: concat ----------
$concatList = Join-Path $outDir "concat.txt"
($clips | ForEach-Object { "file '" + ($_ -replace "/","/") + "'" }) | Set-Content $concatList -Encoding ASCII
$concatMp4 = Join-Path $outDir "concat.mp4"
& $ff -y -v error -f concat -safe 0 -i $concatList -c copy $concatMp4

# ---------- pass 5: background music (soft ambient pad) + mix ----------
# generate a gentle chord pad: C major-ish drone with slow tremolo
$music = Join-Path $outDir "music.wav"
if (-not (Test-Path $music)) {
    & $ff -y -v error -f lavfi -i "sine=frequency=196:duration=1800" `
        -f lavfi -i "sine=frequency=247:duration=1800" `
        -f lavfi -i "sine=frequency=294:duration=1800" `
        -filter_complex "[0:a]volume=0.3[a0];[1:a]volume=0.2[a1];[2:a]volume=0.15[a2];[a0][a1][a2]amix=inputs=3:normalize=0,tremolo=f=0.15:d=0.7,lowpass=f=900[out]" `
        -map "[out]" -ac 1 -ar 44100 $music
}
$final = Join-Path $WorkDir "final.mp4"
$mv = $cfg.music_volume
$concatDur = Get-Duration $concatMp4
& $ff -y -v error -i $concatMp4 -stream_loop -1 -i $music `
    -filter_complex "[0:a]loudnorm=I=-16:TP=-1.5:LRA=11[voice];[1:a]volume=$mv[mus];[voice][mus]amix=inputs=2:duration=first:dropout_transition=3[aout]" `
    -map 0:v -map "[aout]" -c:v copy -c:a aac -b:a 192k -movflags +faststart $final

$finalDur = Get-Duration $final
"DONE: $final  ($([math]::Round($finalDur,1))s = $([math]::Round($finalDur/60,2)) min)"
