# Datefix ikonunu uretir: icon.svg, icon.png (512), datefix.ico (16-256) ve Android vector drawable.
# Tum sekiller 108x108'lik ayni koordinat duzleminde tanimlidir.
Add-Type -AssemblyName System.Drawing
$here = $PSScriptRoot
$repo = Split-Path $here

$C = @{ Bg = '#2E7D32'; BgDark = '#1B5E20'; Card = '#FFFFFF'; Band = '#C8E6C9'; Hill = '#43A047'; Hill2 = '#66BB6A'; Sun = '#FFB300'; Badge = '#FB8C00' }

# ---- SVG
$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108" width="512" height="512">
  <defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#43A047"/><stop offset="1" stop-color="$($C.BgDark)"/></linearGradient></defs>
  <rect width="108" height="108" rx="24" fill="url(#g)"/>
  <rect x="20" y="26" width="62" height="58" rx="9" fill="$($C.Card)"/>
  <path d="M20,35a9,9 0 0 1 9,-9h44a9,9 0 0 1 9,9v5h-62z" fill="$($C.Band)"/>
  <rect x="33" y="19" width="7" height="14" rx="3.5" fill="$($C.Card)"/>
  <rect x="62" y="19" width="7" height="14" rx="3.5" fill="$($C.Card)"/>
  <circle cx="64" cy="52" r="6" fill="$($C.Sun)"/>
  <path d="M26,78l16,-20l10,12l8,-8l16,16z" fill="$($C.Hill)"/>
  <path d="M46,78l14,-16l16,16z" fill="$($C.Hill2)"/>
  <circle cx="80" cy="80" r="17" fill="$($C.Card)"/>
  <circle cx="80" cy="80" r="13.5" fill="$($C.Badge)"/>
  <path d="M73.5,80.5l4.5,4.5l8.5,-9" fill="none" stroke="#FFFFFF" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
"@
[IO.File]::WriteAllText("$here\icon.svg", $svg)

# ---- Android vector (ayni sekiller; gradyan yerine iki tonlu zemin)
$vec = @"
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <path android:fillColor="$($C.Bg)" android:pathData="M24,0h60a24,24 0 0 1 24,24v60a24,24 0 0 1 -24,24h-60a24,24 0 0 1 -24,-24v-60a24,24 0 0 1 24,-24z"/>
    <path android:fillColor="#1A000000" android:pathData="M108,40v44a24,24 0 0 1 -24,24h-44z"/>
    <path android:fillColor="$($C.Card)" android:pathData="M29,26h44a9,9 0 0 1 9,9v40a9,9 0 0 1 -9,9h-44a9,9 0 0 1 -9,-9v-40a9,9 0 0 1 9,-9z"/>
    <path android:fillColor="$($C.Band)" android:pathData="M20,35a9,9 0 0 1 9,-9h44a9,9 0 0 1 9,9v5h-62z"/>
    <path android:fillColor="$($C.Card)" android:pathData="M36.5,19a3.5,3.5 0 0 1 3.5,3.5v7a3.5,3.5 0 0 1 -7,0v-7a3.5,3.5 0 0 1 3.5,-3.5zM65.5,19a3.5,3.5 0 0 1 3.5,3.5v7a3.5,3.5 0 0 1 -7,0v-7a3.5,3.5 0 0 1 3.5,-3.5z"/>
    <path android:fillColor="$($C.Sun)" android:pathData="M64,46a6,6 0 1 1 0,12a6,6 0 1 1 0,-12z"/>
    <path android:fillColor="$($C.Hill)" android:pathData="M26,78l16,-20l10,12l8,-8l16,16z"/>
    <path android:fillColor="$($C.Hill2)" android:pathData="M46,78l14,-16l16,16z"/>
    <path android:fillColor="$($C.Card)" android:pathData="M80,63a17,17 0 1 1 0,34a17,17 0 1 1 0,-34z"/>
    <path android:fillColor="$($C.Badge)" android:pathData="M80,66.5a13.5,13.5 0 1 1 0,27a13.5,13.5 0 1 1 0,-27z"/>
    <path android:fillColor="#00000000" android:strokeColor="#FFFFFF" android:strokeWidth="3.4" android:strokeLineCap="round" android:strokeLineJoin="round" android:pathData="M73.5,80.5l4.5,4.5l8.5,-9"/>
</vector>
"@
[IO.File]::WriteAllText("$repo\android\res\drawable\ic_launcher.xml", $vec)

# ---- PNG cizimi (System.Drawing)
function Col($hex) { [Drawing.ColorTranslator]::FromHtml($hex) }
function RoundRect($x, $y, $w, $h, $r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure(); return $p
}
function Draw-Icon([int]$size) {
    $bmp = New-Object Drawing.Bitmap $size, $size
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
    $s = $size / 108.0
    $g.ScaleTransform($s, $s)
    $bg = RoundRect 0 0 108 108 24
    $br = New-Object Drawing.Drawing2D.LinearGradientBrush ([Drawing.PointF]::new(0, 0)), ([Drawing.PointF]::new(108, 108)), (Col '#43A047'), (Col $C.BgDark)
    $g.FillPath($br, $bg)
    $white = New-Object Drawing.SolidBrush (Col $C.Card)
    $g.FillPath($white, (RoundRect 20 26 62 58 9))
    $g.SetClip((RoundRect 20 26 62 58 9)); $g.FillRectangle((New-Object Drawing.SolidBrush (Col $C.Band)), 20, 26, 62, 14); $g.ResetClip()
    $g.FillPath($white, (RoundRect 33 19 7 14 3.5)); $g.FillPath($white, (RoundRect 62 19 7 14 3.5))
    $g.FillEllipse((New-Object Drawing.SolidBrush (Col $C.Sun)), 58, 46, 12, 12)
    $g.FillPolygon((New-Object Drawing.SolidBrush (Col $C.Hill)), [Drawing.PointF[]]@([Drawing.PointF]::new(26,78),[Drawing.PointF]::new(42,58),[Drawing.PointF]::new(52,70),[Drawing.PointF]::new(60,62),[Drawing.PointF]::new(76,78)))
    $g.FillPolygon((New-Object Drawing.SolidBrush (Col $C.Hill2)), [Drawing.PointF[]]@([Drawing.PointF]::new(46,78),[Drawing.PointF]::new(60,62),[Drawing.PointF]::new(76,78)))
    $g.FillEllipse($white, 63, 63, 34, 34)
    $g.FillEllipse((New-Object Drawing.SolidBrush (Col $C.Badge)), 66.5, 66.5, 27, 27)
    $pen = New-Object Drawing.Pen ([Drawing.Color]::White), 3.4
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
    $g.DrawLines($pen, [Drawing.PointF[]]@([Drawing.PointF]::new(73.5,80.5),[Drawing.PointF]::new(78,85),[Drawing.PointF]::new(86.5,76)))
    $g.Dispose()
    return $bmp
}

$big = Draw-Icon 512
$big.Save("$here\icon.png", [Drawing.Imaging.ImageFormat]::Png); $big.Dispose()
Copy-Item "$here\icon.png" "$repo\desktop\datefix.png" -Force

# ---- ICO (PNG icerikli, Vista+)
$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$pngs = foreach ($sz in $sizes) {
    $b = Draw-Icon $sz; $ms = New-Object IO.MemoryStream; $b.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $b.Dispose(); , $ms.ToArray()
}
$out = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter $out
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
$off = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $sz = $sizes[$i]; $d = $pngs[$i]
    $w.Write([byte]($sz % 256)); $w.Write([byte]($sz % 256)); $w.Write([byte]0); $w.Write([byte]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$d.Length); $w.Write([uint32]$off)
    $off += $d.Length
}
foreach ($d in $pngs) { $w.Write($d) }
$w.Flush(); [IO.File]::WriteAllBytes("$repo\desktop\datefix.ico", $out.ToArray())
Write-Host 'ikonlar hazir'
