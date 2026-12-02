# Datefix (masaustu)
# Fotograf/video dosyalarinin tarihini dosya adindan (veya EXIF'ten) bulup
# Olusturma / Degistirme tarihine yazar. Istege bagli olarak EXIF'i olmayan
# JPG'lere (WhatsApp gibi) cekim tarihi ekler.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:Inv = [Globalization.CultureInfo]::InvariantCulture
$script:MediaExts = @('.jpg','.jpeg','.png','.gif','.bmp','.webp','.heic','.heif','.dng',
                      '.mp4','.mov','.3gp','.mkv','.avi','.webm',
                      '.opus','.mp3','.m4a','.aac','.amr','.ogg','.pdf')

# ---------------------------------------------------------------- tarih bulma
function New-SafeDate($y, $mo, $d, $h = 12, $mi = 0, $s = 0) {
    try {
        $dt = [datetime]::new([int]$y, [int]$mo, [int]$d, [int]$h, [int]$mi, [int]$s)
        if ($dt.Year -lt 1990 -or $dt -gt (Get-Date).AddDays(1)) { return $null }
        return $dt
    } catch { return $null }
}

function Get-DateFromName([string]$fileName) {
    $n = [IO.Path]::GetFileNameWithoutExtension($fileName)
    $script:NameDayOnly = $false   # dosya adinda saat yoksa (WhatsApp vb.) $true olur

    # 20220610_123456 / IMG_20220610_123456 / PXL_20220610_123456789 / Screenshot_20220610-123456
    $m = [regex]::Match($n, '(?<!\d)((?:19|20)\d{2})(\d{2})(\d{2})[_\-\s\.]?(\d{2})(\d{2})(\d{2})')
    if ($m.Success) {
        $dt = New-SafeDate $m.Groups[1].Value $m.Groups[2].Value $m.Groups[3].Value $m.Groups[4].Value $m.Groups[5].Value $m.Groups[6].Value
        if ($dt) { return $dt }
    }

    # 2022-06-10-12-34-56 / 2022-06-10 12.34.56
    $m = [regex]::Match($n, '(?<!\d)((?:19|20)\d{2})[-_.](\d{2})[-_.](\d{2})[ _\-T]+(\d{2})[-_.:h](\d{2})[-_.:m](\d{2})')
    if ($m.Success) {
        $dt = New-SafeDate $m.Groups[1].Value $m.Groups[2].Value $m.Groups[3].Value $m.Groups[4].Value $m.Groups[5].Value $m.Groups[6].Value
        if ($dt) { return $dt }
    }

    # WhatsApp: IMG-20220610-WA0014 -> 10.06.2022 12:00:14 (WA sirasi korunsun diye saniye olarak eklenir)
    $m = [regex]::Match($n, '(?<!\d)((?:19|20)\d{2})(\d{2})(\d{2})-WA(\d{1,5})', 'IgnoreCase')
    if ($m.Success) {
        $dt = New-SafeDate $m.Groups[1].Value $m.Groups[2].Value $m.Groups[3].Value 12 0 0
        if ($dt) { $script:NameDayOnly = $true; return $dt.AddSeconds([int]$m.Groups[4].Value) }
    }

    # Sadece gun: 20220610 veya 2022-06-10 -> 12:00
    $m = [regex]::Match($n, '(?<!\d)((?:19|20)\d{2})[-_.]?(\d{2})[-_.]?(\d{2})(?!\d)')
    if ($m.Success) {
        $dt = New-SafeDate $m.Groups[1].Value $m.Groups[2].Value $m.Groups[3].Value 12 0 0
        if ($dt) { $script:NameDayOnly = $true; return $dt }
    }

    # Milisaniye zaman damgasi: FB_IMG_1654867200000, received_1654867200000
    $m = [regex]::Match($n, '(?<!\d)(1\d{12})(?!\d)')
    if ($m.Success) {
        $dt = [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$m.Groups[1].Value).LocalDateTime
        if ($dt.Year -ge 2005 -and $dt -le (Get-Date).AddDays(1)) { return $dt }
    }
    return $null
}

function Get-ExifDate([string]$path) {
    $ext = [IO.Path]::GetExtension($path).ToLower()
    if ($script:VideoExts -contains $ext) { return (Get-VideoDate $path) }
    if ($ext -notin '.jpg', '.jpeg', '.tif', '.tiff') { return $null }
    $fs = $null; $img = $null
    try {
        $fs = [IO.File]::OpenRead($path)
        $img = [System.Drawing.Image]::FromStream($fs, $false, $false)
        foreach ($id in 0x9003, 0x9004, 0x0132) {
            if ($img.PropertyIdList -contains $id) {
                $s = [Text.Encoding]::ASCII.GetString($img.GetPropertyItem($id).Value).Trim([char]0).Trim()
                $dt = [datetime]::MinValue
                if ([datetime]::TryParseExact($s, 'yyyy:MM:dd HH:mm:ss', $script:Inv, 'None', [ref]$dt)) {
                    if ($dt.Year -ge 1990) { return $dt }
                }
            }
        }
    } catch { } finally {
        if ($img) { $img.Dispose() }
        if ($fs) { $fs.Dispose() }
    }
    return $null
}

# ---------------------------------------------------------------- EXIF yazma
# EXIF'i hic olmayan JPG'lere (WhatsApp vb.) kayipsiz bir EXIF blogu ekler:
# DateTime, DateTimeOriginal, DateTimeDigitized. Goruntu verisine dokunmaz.
function New-ExifSegment([datetime]$dt) {
    $s = [byte[]]([Text.Encoding]::ASCII.GetBytes($dt.ToString('yyyy:MM:dd HH:mm:ss', $script:Inv)) + [byte]0)  # 20 bayt
    $ms = New-Object IO.MemoryStream
    $w = New-Object IO.BinaryWriter($ms)
    $w.Write([byte[]](0x49, 0x49, 0x2A, 0x00)); $w.Write([uint32]8)          # TIFF baslik (little endian)
    $w.Write([uint16]2)                                                       # IFD0: 2 kayit
    $w.Write([uint16]0x0132); $w.Write([uint16]2); $w.Write([uint32]20); $w.Write([uint32]38)
    $w.Write([uint16]0x8769); $w.Write([uint16]4); $w.Write([uint32]1);  $w.Write([uint32]58)
    $w.Write([uint32]0)
    $w.Write($s)                                                              # 38..57
    $w.Write([uint16]2)                                                       # Exif IFD @58
    $w.Write([uint16]0x9003); $w.Write([uint16]2); $w.Write([uint32]20); $w.Write([uint32]88)
    $w.Write([uint16]0x9004); $w.Write([uint16]2); $w.Write([uint32]20); $w.Write([uint32]108)
    $w.Write([uint32]0)
    $w.Write($s); $w.Write($s)                                                # 88..127
    $w.Flush()
    $tiff = $ms.ToArray()
    $len = 2 + 6 + $tiff.Length
    return [byte[]]([byte[]](0xFF, 0xE1, ($len -shr 8), ($len -band 0xFF), 0x45, 0x78, 0x69, 0x66, 0, 0) + $tiff)
}

# Donus: 'yazildi' | 'zaten-var' | 'jpg-degil' | 'hata: ...'
function Add-ExifDate([string]$path, [datetime]$dt) {
    try {
        $bytes = [IO.File]::ReadAllBytes($path)
        if ($bytes.Length -lt 4 -or $bytes[0] -ne 0xFF -or $bytes[1] -ne 0xD8) { return 'jpg-degil' }
        $pos = 2; $insertAt = 2
        while ($pos + 4 -lt $bytes.Length -and $bytes[$pos] -eq 0xFF) {
            $marker = $bytes[$pos + 1]
            if ($marker -eq 0xDA -or $marker -eq 0xD9) { break }
            $segLen = $bytes[$pos + 2] * 256 + $bytes[$pos + 3]
            if ($marker -eq 0xE1 -and $pos + 10 -lt $bytes.Length -and
                [Text.Encoding]::ASCII.GetString($bytes, $pos + 4, 4) -eq 'Exif') { return 'zaten-var' }
            if ($marker -eq 0xE0 -and $pos -eq 2) { $insertAt = $pos + 2 + $segLen }  # JFIF'ten sonra ekle
            $pos += 2 + $segLen
        }
        $seg = New-ExifSegment $dt
        $out = New-Object byte[] ($bytes.Length + $seg.Length)
        [Array]::Copy($bytes, 0, $out, 0, $insertAt)
        [Array]::Copy($seg, 0, $out, $insertAt, $seg.Length)
        [Array]::Copy($bytes, $insertAt, $out, $insertAt + $seg.Length, $bytes.Length - $insertAt)
        $tmp = $path + '.ftd_tmp'
        [IO.File]::WriteAllBytes($tmp, $out)
        [IO.File]::Copy($tmp, $path, $true)
        [IO.File]::Delete($tmp)
        return 'yazildi'
    } catch { return "hata: $($_.Exception.Message)" }
}

# ---------------------------------------------------------------- video (MP4/MOV/3GP)
# Videonun icindeki cekim tarihi mvhd/tkhd/mdhd kutularinda durur (1904'ten beri saniye, UTC).
# Ayni boyutta yerinde degistirilir: goruntu/ses verisine dokunulmaz, dosya boyutu degismez.
$script:VideoExts = @('.mp4', '.mov', '.3gp', '.m4v')
$script:Mp4Epoch = [datetime]::new(1904, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)

function Read-BE32([byte[]]$b, [int64]$o) {
    return [int64]$b[$o] * 16777216 + [int64]$b[$o + 1] * 65536 + [int64]$b[$o + 2] * 256 + [int64]$b[$o + 3]
}
function Write-BE([byte[]]$b, [int64]$o, [uint64]$v, [int]$n) {
    for ($k = $n - 1; $k -ge 0; $k--) { $b[$o + $k] = [byte]($v -band 0xFF); $v = [uint64][math]::Floor($v / 256) }
}

# Dosyadaki moov kutusunu bulur, belleğe okur: @{ Pos; Bytes } veya $null
function Read-Moov([IO.FileStream]$fs) {
    $pos = 0L; $len = $fs.Length; $h = New-Object byte[] 16
    while ($pos + 8 -le $len) {
        $fs.Position = $pos; [void]$fs.Read($h, 0, 16)
        $size = Read-BE32 $h 0
        $type = [Text.Encoding]::ASCII.GetString($h, 4, 4)
        if ($size -eq 1) { $size = (Read-BE32 $h 8) * 4294967296 + (Read-BE32 $h 12) }
        elseif ($size -eq 0) { $size = $len - $pos }
        if ($size -lt 8) { return $null }
        if ($type -eq 'moov') {
            if ($size -gt 64MB -or $pos + $size -gt $len) { return $null }
            $buf = New-Object byte[] $size
            $fs.Position = $pos; [void]$fs.Read($buf, 0, $size)
            return @{ Pos = $pos; Bytes = $buf }
        }
        $pos += $size
    }
    return $null
}

# moov icindeki mvhd / tkhd / mdhd kutularinin tarih alanlarini listeler
function Get-Mp4TimeBoxes([byte[]]$b, [int64]$start, [int64]$end, $list) {
    $p = $start
    while ($p + 8 -le $end) {
        $size = Read-BE32 $b $p
        $type = [Text.Encoding]::ASCII.GetString($b, $p + 4, 4)
        $hdr = 8
        if ($size -eq 1) { $size = (Read-BE32 $b ($p + 8)) * 4294967296 + (Read-BE32 $b ($p + 12)); $hdr = 16 }
        elseif ($size -eq 0) { $size = $end - $p }
        if ($size -lt 8 -or $p + $size -gt $end) { break }
        if ($type -eq 'trak' -or $type -eq 'mdia') { Get-Mp4TimeBoxes $b ($p + $hdr) ($p + $size) $list }
        elseif ($type -eq 'mvhd' -or $type -eq 'tkhd' -or $type -eq 'mdhd') {
            $list.Add(@{ Type = $type; Ver = $b[$p + $hdr]; Off = $p + $hdr + 4 })
        }
        $p += $size
    }
}

function Get-VideoDate([string]$path) {
    $fs = $null
    try {
        $fs = [IO.File]::OpenRead($path)
        $moov = Read-Moov $fs
        if (-not $moov) { return $null }
        $list = New-Object System.Collections.Generic.List[object]
        $b = $moov.Bytes
        Get-Mp4TimeBoxes $b 8 $b.Length $list
        $mv = $list | Where-Object { $_.Type -eq 'mvhd' } | Select-Object -First 1
        if (-not $mv) { return $null }
        if ($mv.Ver -eq 1) { $secs = (Read-BE32 $b $mv.Off) * 4294967296 + (Read-BE32 $b ($mv.Off + 4)) }
        else { $secs = Read-BE32 $b $mv.Off }
        if ($secs -le 0) { return $null }
        $dt = $script:Mp4Epoch.AddSeconds($secs).ToLocalTime()
        if ($dt.Year -lt 1990 -or $dt -gt (Get-Date).AddDays(1)) { return $null }
        return $dt
    } catch { return $null } finally { if ($fs) { $fs.Dispose() } }
}

# Ust seviye kutular dosyanin sonuna tam oturuyor mu (boyutu 0 olan "sona kadar" kutu yok)?
function Test-Mp4Chain([IO.FileStream]$fs) {
    $len = $fs.Length; $pos = 0L; $h = New-Object byte[] 16
    while ($pos -lt $len) {
        $fs.Position = $pos; if ($fs.Read($h, 0, 16) -lt 8) { return $false }
        $size = [uint64](Read-BE32 $h 0)
        if ($size -eq 1) { $size = [uint64](Read-BE32 $h 8) * 4294967296 + (Read-BE32 $h 12) }
        elseif ($size -eq 0) { return $false }
        if ($size -lt 8) { return $false }
        $pos += $size
    }
    return ($pos -eq $len)
}

# Donus: 'yazildi' | 'video-okunamadi' | 'hata: ...'
function Set-VideoDate([string]$path, [datetime]$dt) {
    $fs = $null
    try {
        $fs = [IO.File]::Open($path, 'Open', 'ReadWrite', 'None')
        $moov = Read-Moov $fs
        if (-not $moov) { return 'video-okunamadi' }
        $b = $moov.Bytes
        $list = New-Object System.Collections.Generic.List[object]
        Get-Mp4TimeBoxes $b 8 $b.Length $list
        if ($list.Count -eq 0) { return 'video-okunamadi' }
        $secs = [uint64][math]::Floor(($dt.ToUniversalTime() - $script:Mp4Epoch).TotalSeconds)
        foreach ($e in $list) {
            if ($e.Ver -eq 1) { Write-BE $b $e.Off $secs 8; Write-BE $b ($e.Off + 8) $secs 8 }
            else { Write-BE $b $e.Off $secs 4; Write-BE $b ($e.Off + 4) $secs 4 }
        }
        $fs.Position = $moov.Pos
        $fs.Write($b, 0, $b.Length)
        # Xiaomi Galeri boyutu degismeyen dosyayi yeniden okumuyor: zincir saglamsa sona 8 baytlik bos 'free' kutusu ekle
        if (Test-Mp4Chain $fs) { $fs.Position = $fs.Length; $fs.Write([byte[]](0, 0, 0, 8, 0x66, 0x72, 0x65, 0x65), 0, 8) }
        $fs.Flush()
        return 'yazildi'
    } catch { return "hata: $($_.Exception.Message)" } finally { if ($fs) { $fs.Dispose() } }
}

# ---------------------------------------------------------------- telefon (USB / adb)
# Telefon MTP ile bagliyken Windows dosya tarihini degistiremez. Bunun yerine
# "USB hata ayiklama" uzerinden adb ile dogrudan telefondaki dosyalara islem yapilir.
$script:AdbExe = $null
$script:AdbSerial = $null
$script:GuiUp = $false
$script:OnProgress = $null
$script:PhoneCandidates = @(
    '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images',
    '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Video',
    '/sdcard/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Animated Gifs',
    '/sdcard/WhatsApp/Media/WhatsApp Images',
    '/sdcard/WhatsApp/Media/WhatsApp Video',
    '/sdcard/DCIM/Camera', '/sdcard/DCIM/WhatsApp', '/sdcard/DCIM/Screenshots',
    '/sdcard/Pictures/Whatsapp', '/sdcard/Pictures/Screenshots',
    '/sdcard/DCIM', '/sdcard/Pictures', '/sdcard/Movies', '/sdcard/Download')

function Show-Progress([string]$text) { if ($script:OnProgress) { & $script:OnProgress $text } }

function Get-AdbExe {
    if ($script:AdbExe) { return $script:AdbExe }
    $c = Get-Command adb.exe -ErrorAction SilentlyContinue
    if ($c) { $script:AdbExe = $c.Source; return $script:AdbExe }
    foreach ($p in @("$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe", (Join-Path $PSScriptRoot 'platform-tools\adb.exe'))) {
        if (Test-Path -LiteralPath $p) { $script:AdbExe = $p; return $p }
    }
    return $null
}

function ConvertTo-WinArg([string]$a) {
    if ($a -and $a -notmatch '[\s"]') { return $a }
    return '"' + (($a -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}
function ConvertTo-ShArg([string]$s) { return "'" + $s.Replace("'", "'\''") + "'" }

# adb'yi calistirir; cikisi satir satir okur, beklerken pencereyi canli tutar.
function Invoke-Adb([string[]]$ArgList, [scriptblock]$OnLine = $null) {
    $exe = Get-AdbExe
    if (-not $exe) { throw 'adb bulunamadı.' }
    $all = New-Object System.Collections.Generic.List[string]
    if ($script:AdbSerial) { $all.Add('-s'); $all.Add($script:AdbSerial) }
    foreach ($a in $ArgList) { $all.Add($a) }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = (($all | ForEach-Object { ConvertTo-WinArg $_ }) -join ' ')
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8; $psi.StandardErrorEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $errTask = $p.StandardError.ReadToEndAsync()
    $lines = New-Object System.Collections.Generic.List[string]
    while ($true) {
        $t = $p.StandardOutput.ReadLineAsync()
        while (-not $t.Wait(100)) { if ($script:GuiUp) { [Windows.Forms.Application]::DoEvents() } }
        $l = $t.Result
        if ($null -eq $l) { break }
        $lines.Add($l)
        if ($OnLine) { & $OnLine $l }
        if ($script:GuiUp -and $lines.Count % 500 -eq 0) { [Windows.Forms.Application]::DoEvents() }
    }
    $p.WaitForExit()
    return [pscustomobject]@{ Code = $p.ExitCode; Out = $lines; Err = $errTask.Result }
}

# Komutlari bir dosyaya yazip telefona gonderir ve orada calistirir (tirnak sorunlari olmasin diye).
function Invoke-PhoneScript([string]$Body, [scriptblock]$OnLine = $null) {
    $local = Join-Path $env:TEMP ('ftd_' + [guid]::NewGuid().ToString('N') + '.sh')
    [IO.File]::WriteAllText($local, $Body.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding($false)))
    try {
        $r = Invoke-Adb @('push', $local, '/data/local/tmp/ftd_run.sh')
        if ($r.Code -ne 0) { throw "Komut dosyası telefona gönderilemedi: $($r.Err)" }
        return (Invoke-Adb @('shell', 'sh /data/local/tmp/ftd_run.sh; rm -f /data/local/tmp/ftd_run.sh') $OnLine)
    } finally { Remove-Item -LiteralPath $local -ErrorAction SilentlyContinue }
}

# Basariliysa $null, degilse kullaniciya gosterilecek mesaj dondurur.
function Connect-Phone {
    if (-not (Get-AdbExe)) {
        return "adb (Android platform-tools) bulunamadı.`n`nGoogle'ın 'SDK Platform-Tools' paketini indirip içindeki 'platform-tools' klasörünü bu programın yanına koyun."
    }
    $script:AdbSerial = $null
    $r = Invoke-Adb @('devices')
    $ok = @(); $wait = @()
    foreach ($l in $r.Out) {
        if ($l -match '^(\S+)\s+device\s*$') { $ok += $Matches[1] }
        elseif ($l -match '^(\S+)\s+(unauthorized|offline|authorizing)') { $wait += $Matches[1] }
    }
    if ($ok.Count -gt 0) { $script:AdbSerial = $ok[0]; return $null }
    if ($wait.Count -gt 0) {
        return "Telefon bağlı ama bu bilgisayara henüz izin verilmemiş.`n`nTelefonun ekranındaki 'USB hata ayıklamaya izin verilsin mi?' sorusunda 'Bu bilgisayara her zaman izin ver'i işaretleyip 'İzin ver'e dokunun, sonra tekrar deneyin."
    }
    return "Telefon bulunamadı.`n`n1) Telefonu USB kablosuyla bağlayın.`n2) Ayarlar > Telefon hakkında > 'OS sürümü' yazısına 7 kez dokunun (Geliştirici seçenekleri açılır).`n3) Ayarlar > Ek ayarlar > Geliştirici seçenekleri > 'USB hata ayıklama'yı açın.`n4) Telefonda çıkan izin sorusuna 'İzin ver' deyin ve tekrar deneyin."
}

function Get-PhoneFolders {
    $body = ($script:PhoneCandidates | ForEach-Object {
            'd=' + (ConvertTo-ShArg $_) + '; [ -d "$d" ] && echo "D|$(find "$d" -type f 2>/dev/null | wc -l)|$d"'
        }) -join "`n"
    $r = Invoke-PhoneScript ($body + "`ntrue")
    foreach ($l in $r.Out) {
        if ($l -match '^D\|\s*(\d+)\|(.+)$') { [pscustomobject]@{ Path = $Matches[2]; Count = [int]$Matches[1] } }
    }
}

# Klasordeki dosyalari, degistirme tarihlerini, boyutlarini ve (JPG icin) EXIF tarihlerini toplu okur.
function Get-PhoneFiles([string[]]$dirs) {
    $pat = '(19|20)[0-9]{2}:[01][0-9]:[0-3][0-9] [0-2][0-9]:[0-5][0-9]:[0-5][0-9]'
    $sb = New-Object Text.StringBuilder
    foreach ($d in $dirs) {
        $q = ConvertTo-ShArg $d
        # Not: toybox'ta 'find -exec ... {} +' cok dosyada "Argument list too long" verip kesiliyor; -printf ve xargs kullan.
        [void]$sb.AppendLine("find $q -type f -printf 'F|%T@|%s|%p\n' 2>/dev/null")
        [void]$sb.AppendLine("find $q -type f -name .nomedia -printf 'N|%p\n' 2>/dev/null")
        # EXIF burada okunmaz: toybox grep binlerce dosyada cok yavas (23 bin dosyada 10+ dk).
        # Icerideki tarih, "Uygula" sirasinda dosya bilgisayara alininca okunur (Invoke-PhoneChunk).
    }
    [void]$sb.AppendLine('true')
    $cnt = @{ N = 0 }
    $r = Invoke-PhoneScript $sb.ToString() { param($l) $cnt.N++; if ($cnt.N % 1000 -eq 0) { Show-Progress "Telefon taranıyor... $($cnt.N)" } }
    $files = [ordered]@{}
    $exif = @{}
    # .nomedia olan klasorler galeride gorunmez (ornegin WhatsApp 'Sent'): atla
    $noMedia = @($r.Out | Where-Object { $_ -like 'N|*/.nomedia' } | ForEach-Object { $_.Substring(2, $_.Length - 2 - '.nomedia'.Length) } | Where-Object { $_.Length -gt 1 })
    $script:PhoneSkippedNoMedia = 0
    foreach ($l in $r.Out) {
        if ($l -match '^F\|' -and $noMedia.Count -gt 0) {
            $hit = $false; foreach ($nm in $noMedia) { if ($l.Contains('|' + $nm)) { $hit = $true; break } }
            if ($hit) { $script:PhoneSkippedNoMedia++; continue }
        }
        if ($l -match '^F\|(\d+)(?:\.\d+)?\|(\d+)\|(.+)$') {
            $path = $Matches[3]
            if ($path -match '/\.') { continue }   # gizli dosya/klasorler (.thumbnails, .Statuses, .trashed...)
            if ($script:MediaExts -notcontains [IO.Path]::GetExtension($path).ToLower()) { continue }
            $files[$path] = [pscustomobject]@{
                Path  = $path
                Mtime = [DateTimeOffset]::FromUnixTimeSeconds([int64]$Matches[1]).LocalDateTime
                Size  = [int64]$Matches[2]
            }
        } elseif ($l -match '^X\|(.+):((?:19|20)\d{2}:\d{2}:\d{2} \d{2}:\d{2}:\d{2})$') {
            if (-not $exif.ContainsKey($Matches[1])) {
                $dt = [datetime]::MinValue
                if ([datetime]::TryParseExact($Matches[2], 'yyyy:MM:dd HH:mm:ss', $script:Inv, 'None', [ref]$dt) -and $dt.Year -ge 1990) {
                    $exif[$Matches[1]] = $dt
                }
            }
        }
    }
    foreach ($f in $files.Values) { $f | Add-Member -NotePropertyName Exif -NotePropertyValue $exif[$f.Path] }
    return @($files.Values)
}

function ConvertTo-FileUri([string]$path) {
    return 'file://' + (($path.Split('/') | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/')
}

# Telefondaki dosyalarin degistirme tarihini ayarlar ve galeriye haber verir.
# $list: .Dev ve .Date alanlari olan nesneler. Donus: her eleman icin $true/$false.
function Invoke-PhoneTouch($list) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('n=0')
    [void]$sb.AppendLine('sc() { am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "$1" >/dev/null 2>&1; }')
    for ($i = 0; $i -lt $list.Count; $i++) {
        $it = $list[$i]
        $q = ConvertTo-ShArg $it.Dev
        $t = $it.Date.ToString('yyyyMMddHHmm.ss', $script:Inv)
        [void]$sb.AppendLine("touch -m -t $t $q && echo 'T|$i' || echo 'E|$i'")
        [void]$sb.AppendLine("sc $(ConvertTo-ShArg (ConvertTo-FileUri $it.Dev)) &")
        [void]$sb.AppendLine('n=$((n+1)); if [ $n -ge 8 ]; then wait; n=0; fi')
    }
    [void]$sb.AppendLine('wait')
    $res = New-Object bool[] $list.Count
    $cnt = @{ N = 0; Total = $list.Count }
    $r = Invoke-PhoneScript $sb.ToString() { param($l) $cnt.N++; if ($cnt.N % 200 -eq 0) { Show-Progress "Telefon: tarihler ayarlanıyor... $($cnt.N) / $($cnt.Total)" } }
    foreach ($l in $r.Out) { if ($l -match '^T\|(\d+)$') { $res[[int]$Matches[1]] = $true } }
    return , $res
}

# Bir klasordeki bir grup dosyayi bilgisayara alir, icine tarih yazar, geri gonderir.
function Invoke-PhoneChunk([string]$dir, $chunk, [string]$tmpRoot, [int]$mode, [bool]$useNewMtime) {
    $td = Join-Path $tmpRoot 'c'
    if (Test-Path -LiteralPath $td) { Remove-Item -LiteralPath $td -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $td | Out-Null
    $null = Invoke-Adb (@('pull') + @($chunk | ForEach-Object { $_.Dev }) + @($td))
    $push = New-Object System.Collections.Generic.List[object]
    foreach ($it in $chunk) {
        $lf = Join-Path $td ([IO.Path]::GetFileName($it.Dev))
        if (-not (Test-Path -LiteralPath $lf)) { $it.Note = ' (telefondan alınamadı)'; continue }
        $isVideo = $script:VideoExts -contains [IO.Path]::GetExtension($lf).ToLower()
        $existing = if ($isVideo) { Get-VideoDate $lf } else { Get-ExifDate $lf }
        if ($existing) { $it.Info.Exif = $existing; if ($mode -ne 1) { $it.Date = $existing }; continue }
        $res = if ($isVideo) { Set-VideoDate $lf $it.Date } else { Add-ExifDate $lf $it.Date }
        if ($res -ne 'yazildi') { $it.Note = " (içine yazılamadı: $res)"; continue }
        $mt = if ($useNewMtime) { $it.Date } else { $it.Info.Mtime }
        [IO.File]::SetLastWriteTime($lf, $mt)
        $it.Kind = if ($isVideo) { ' +video tarihi' } else { ' +EXIF' }
        $push.Add([pscustomobject]@{ It = $it; Local = $lf })
    }
    $n = 0
    if ($push.Count -gt 0) {
        $r = Invoke-Adb (@('push') + @($push | ForEach-Object { $_.Local }) + @($dir + '/'))
        foreach ($p in $push) {
            if ($r.Code -eq 0) { $p.It.Info.Exif = $p.It.Date; $p.It.Note = $p.It.Kind; $n++ }
            else { $p.It.Note = ' (telefona geri gönderilemedi)' }
        }
        # adb push telefondaki dosyanin tarihini "simdi" yapar; eski tarihe geri cek
        # (yeni tarih isteniyorsa bunu zaten Invoke-PhoneTouch yapacak)
        if ($r.Code -eq 0 -and -not $useNewMtime) {
            $null = Invoke-PhoneTouch @($push | ForEach-Object { [pscustomobject]@{ Dev = $_.It.Dev; Date = $_.It.Info.Mtime } })
        }
    }
    Remove-Item -LiteralPath $td -Recurse -Force -ErrorAction SilentlyContinue
    return $n
}

# $items: .Dev .Date .Info .Note .Kind alanlari. Klasor klasor, 100'erli (en fazla ~1 GB) gruplar halinde isler.
function Invoke-PhoneWriteInside($items, [int]$mode, [bool]$useNewMtime) {
    $tmpRoot = Join-Path $env:TEMP ('ftd_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $written = 0; $done = 0; $total = @($items).Count
    try {
        foreach ($g in ($items | Group-Object { $_.Dev.Substring(0, $_.Dev.LastIndexOf('/')) })) {
            $chunk = New-Object System.Collections.Generic.List[object]; $bytes = 0L; $len = 0
            foreach ($it in $g.Group) {
                $chunk.Add($it); $bytes += $it.Info.Size; $len += $it.Dev.Length + 3
                if ($chunk.Count -ge 100 -or $bytes -ge 1GB -or $len -ge 20000) {
                    $written += Invoke-PhoneChunk $g.Name $chunk $tmpRoot $mode $useNewMtime
                    $done += $chunk.Count; Show-Progress "Telefon: fotoğraf/video içine tarih yazılıyor... $done / $total"
                    $chunk = New-Object System.Collections.Generic.List[object]; $bytes = 0L; $len = 0
                }
            }
            if ($chunk.Count -gt 0) {
                $written += Invoke-PhoneChunk $g.Name $chunk $tmpRoot $mode $useNewMtime
                $done += $chunk.Count; Show-Progress "Telefon: fotoğraf/video içine tarih yazılıyor... $done / $total"
            }
        }
    } finally { Remove-Item -LiteralPath $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue }
    return $written
}

if ($env:FTD_NOGUI) { return }   # test icin: sadece fonksiyonlari yukle

# ---------------------------------------------------------------- arayuz
[System.Windows.Forms.Application]::EnableVisualStyles()
$script:Info = @{}   # yol -> @{ Name=[datetime]; Exif=[datetime] }
$fmt = 'dd.MM.yyyy HH:mm:ss'

# renkler
function Get-Col([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml($hex) }
$script:Clr = @{
    Green = Get-Col '#2E7D32'; GreenDark = Get-Col '#1B5E20'; GreenLight = Get-Col '#E8F5E9'; GreenHover = Get-Col '#388E3C'
    Bg = Get-Col '#F2F4F3'; Card = [System.Drawing.Color]::White; Text = Get-Col '#1F2421'; Sub = Get-Col '#6B7280'
    Line = Get-Col '#E5E7EB'; Head = Get-Col '#F7F9F8'; Red = Get-Col '#C62828'; Blue = Get-Col '#1565C0'
}
$script:FontUi = New-Object System.Drawing.Font('Segoe UI', 9.5)
$script:FontBold = New-Object System.Drawing.Font('Segoe UI Semibold', 9.5)

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Datefix'
$form.Size = New-Object System.Drawing.Size(1280, 760)
$form.MinimumSize = New-Object System.Drawing.Size(900, 500)
$form.StartPosition = 'CenterScreen'
$form.Font = $script:FontUi
$form.BackColor = $script:Clr.Bg
$iconPath = Join-Path $PSScriptRoot 'datefix.ico'
if (Test-Path -LiteralPath $iconPath) { $form.Icon = New-Object System.Drawing.Icon($iconPath) }

# --- baslik
$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 68; $header.BackColor = $script:Clr.Green
$logo = New-Object System.Windows.Forms.PictureBox
$logo.Size = '44,44'; $logo.Location = '18,12'; $logo.SizeMode = 'Zoom'; $logo.BackColor = 'Transparent'
$logoPath = Join-Path $PSScriptRoot 'datefix.png'
if (Test-Path -LiteralPath $logoPath) { $logo.Image = [System.Drawing.Image]::FromFile($logoPath) }
$title = New-Object System.Windows.Forms.Label
$title.Text = 'Datefix'; $title.ForeColor = 'White'; $title.AutoSize = $true; $title.Location = '72,10'
$title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
$subtitle = New-Object System.Windows.Forms.Label
$subtitle.Text = 'Fotoğraf ve videoların tarihini dosya adındaki tarihe göre düzeltir'
$subtitle.ForeColor = Get-Col '#D7EBD8'; $subtitle.AutoSize = $true; $subtitle.Location = '74,40'
$header.Controls.AddRange(@($logo, $title, $subtitle))

function Set-ButtonStyle($b, [string]$kind = 'normal') {
    $b.FlatStyle = 'Flat'; $b.Cursor = 'Hand'; $b.Font = $script:FontBold
    $b.FlatAppearance.BorderSize = 1
    switch ($kind) {
        'primary' {
            $b.BackColor = $script:Clr.Green; $b.ForeColor = 'White'; $b.FlatAppearance.BorderSize = 0
            $b.FlatAppearance.MouseOverBackColor = $script:Clr.GreenHover; $b.FlatAppearance.MouseDownBackColor = $script:Clr.GreenDark
        }
        'accent' {
            $b.BackColor = $script:Clr.GreenLight; $b.ForeColor = $script:Clr.GreenDark; $b.FlatAppearance.BorderColor = Get-Col '#A5D6A7'
            $b.FlatAppearance.MouseOverBackColor = Get-Col '#DCEFDD'
        }
        default {
            $b.BackColor = 'White'; $b.ForeColor = $script:Clr.Text; $b.FlatAppearance.BorderColor = Get-Col '#D1D5DB'
            $b.FlatAppearance.MouseOverBackColor = Get-Col '#F3F4F6'
        }
    }
}

# --- arac cubugu
$top = New-Object System.Windows.Forms.FlowLayoutPanel
$top.Dock = 'Top'; $top.AutoSize = $true; $top.AutoSizeMode = 'GrowAndShrink'; $top.Padding = '14,12,14,4'
$top.BackColor = $script:Clr.Bg
function New-Btn($text, $w = 130, $kind = 'normal') {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.Width = $w; $b.Height = 34; $b.Margin = '0,0,8,8'
    Set-ButtonStyle $b $kind
    $top.Controls.Add($b); return $b
}
function Add-Gap { $s = New-Object System.Windows.Forms.Panel; $s.Width = 14; $s.Height = 34; $s.Margin = '0,0,8,8'; $top.Controls.Add($s) }
$btnFiles = New-Btn '+  Dosya ekle' 115
$btnFolder = New-Btn 'Klasör ekle' 110
$btnPhone = New-Btn 'Telefondan ekle (USB)' 185 'accent'
Add-Gap
$btnAll = New-Btn 'Tümünü işaretle' 125
$btnNone = New-Btn 'İşaretleri kaldır' 125
$btnMarkSel = New-Btn 'Seçilenleri işaretle' 140
Add-Gap
$btnClear = New-Btn 'Listeyi temizle' 120
$btnUndo = New-Btn '↶  Geri al…' 105

# --- tablo (beyaz kart)
$gridHost = New-Object System.Windows.Forms.Panel
$gridHost.Dock = 'Fill'; $gridHost.Padding = '14,4,14,10'; $gridHost.BackColor = $script:Clr.Bg

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Dock = 'Fill'
$grid.AllowUserToAddRows = $false
$grid.AllowUserToDeleteRows = $true
$grid.AllowUserToResizeRows = $false
$grid.RowHeadersVisible = $false
$grid.SelectionMode = 'FullRowSelect'
$grid.AutoSizeColumnsMode = 'Fill'
$grid.AllowDrop = $true
$grid.BorderStyle = 'None'
$grid.BackgroundColor = $script:Clr.Card
$grid.GridColor = $script:Clr.Line
$grid.CellBorderStyle = 'SingleHorizontal'
$grid.EnableHeadersVisualStyles = $false
$grid.ColumnHeadersBorderStyle = 'None'
$grid.ColumnHeadersHeightSizeMode = 'DisableResizing'
$grid.ColumnHeadersHeight = 38
$grid.ColumnHeadersDefaultCellStyle.BackColor = $script:Clr.Head
$grid.ColumnHeadersDefaultCellStyle.ForeColor = $script:Clr.Sub
$grid.ColumnHeadersDefaultCellStyle.Font = $script:FontBold
$grid.ColumnHeadersDefaultCellStyle.SelectionBackColor = $script:Clr.Head
$grid.ColumnHeadersDefaultCellStyle.Padding = '6,0,0,0'
$grid.ColumnHeadersDefaultCellStyle.WrapMode = 'False'
$grid.RowTemplate.Height = 30
$grid.DefaultCellStyle.Padding = '6,0,0,0'
$grid.DefaultCellStyle.ForeColor = $script:Clr.Text
$grid.DefaultCellStyle.SelectionBackColor = $script:Clr.GreenLight
$grid.DefaultCellStyle.SelectionForeColor = $script:Clr.Text
$grid.AlternatingRowsDefaultCellStyle.BackColor = Get-Col '#FAFBFA'
$grid.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($grid, $true, $null)

$colChk = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
$colChk.Name = 'Sec'; $colChk.HeaderText = '✔'; $colChk.FillWeight = 10; $colChk.ValueType = [bool]
[void]$grid.Columns.Add($colChk)
foreach ($c in @(
        @('Dosya', 'Dosya', 120), @('Olusturma', 'Oluşturma', 55), @('Degistirme', 'Değiştirme', 55),
        @('AdTarih', 'Dosya adından', 55), @('ExifTarih', 'İçindeki çekim tarihi', 60),
        @('Yeni', 'Yeni tarih', 55), @('Durum', 'Durum', 55), @('Yol', 'Yol', 10))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.FillWeight = $c[2]; $col.ReadOnly = $true
    [void]$grid.Columns.Add($col)
}
$grid.Columns['Yol'].Visible = $false
$grid.Columns['Yeni'].DefaultCellStyle.Font = $script:FontBold
$grid.Columns['Yeni'].DefaultCellStyle.ForeColor = $script:Clr.Green
$grid.Columns['Yeni'].DefaultCellStyle.SelectionForeColor = $script:Clr.GreenDark
$grid.Columns['Degistirme'].DefaultCellStyle.ForeColor = $script:Clr.Sub
$grid.Columns['Olusturma'].DefaultCellStyle.ForeColor = $script:Clr.Sub

# bos tabloda ipucu
$grid.Add_Paint({
    param($s, $e)
    if ($s.Rows.Count -gt 0) { return }
    $r = $s.ClientRectangle; $r.Y += $s.ColumnHeadersHeight; $r.Height -= $s.ColumnHeadersHeight
    $f1 = New-Object System.Drawing.Font('Segoe UI Semibold', 13)
    $sf = New-Object System.Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $txt = "Fotoğraf ve videoları buraya sürükleyip bırakın`n`nya da yukarıdan dosya, klasör veya telefon ekleyin"
    $e.Graphics.DrawString($txt, $f1, (New-Object System.Drawing.SolidBrush (Get-Col '#9CA3AF')), [System.Drawing.RectangleF]$r, $sf)
})
$gridHost.Controls.Add($grid)

# --- alt panel
$bottom = New-Object System.Windows.Forms.TableLayoutPanel
$bottom.Dock = 'Bottom'; $bottom.AutoSize = $true; $bottom.AutoSizeMode = 'GrowAndShrink'
$bottom.ColumnCount = 2; $bottom.RowCount = 1; $bottom.Padding = '14,10,14,12'
$bottom.BackColor = $script:Clr.Card
[void]$bottom.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('Percent', 100)))
[void]$bottom.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle('AutoSize')))
$bottom.Add_Paint({ param($s, $e) $e.Graphics.DrawLine((New-Object System.Drawing.Pen $script:Clr.Line), 0, 0, $s.Width, 0) })

$opts = New-Object System.Windows.Forms.FlowLayoutPanel
$opts.AutoSize = $true; $opts.AutoSizeMode = 'GrowAndShrink'; $opts.Dock = 'Fill'; $opts.WrapContents = $true

$lblMode = New-Object System.Windows.Forms.Label
$lblMode.Text = 'Tarih kaynağı'; $lblMode.AutoSize = $true; $lblMode.Margin = '3,7,6,3'; $lblMode.Font = $script:FontBold
$cmbMode = New-Object System.Windows.Forms.ComboBox
$cmbMode.DropDownStyle = 'DropDownList'; $cmbMode.Width = 300
[void]$cmbMode.Items.AddRange(@('Otomatik (önce içindeki tarih, yoksa dosya adı)', 'Sadece dosya adı', 'Sadece içindeki tarih'))
$cmbMode.SelectedIndex = 0

$chkCreate = New-Object System.Windows.Forms.CheckBox
$chkCreate.Text = 'Oluşturma tarihini ayarla'; $chkCreate.Checked = $true; $chkCreate.AutoSize = $true; $chkCreate.Margin = '18,6,3,3'
$chkModify = New-Object System.Windows.Forms.CheckBox
$chkModify.Text = 'Değiştirme tarihini ayarla'; $chkModify.Checked = $true; $chkModify.AutoSize = $true; $chkModify.Margin = '12,6,3,3'
$chkExif = New-Object System.Windows.Forms.CheckBox
$chkExif.Text = 'İçinde çekim tarihi olmayan JPG ve videolara tarih yaz (galeri "çekim tarihi"ni buradan okur)'
$chkExif.Checked = $true; $chkExif.AutoSize = $true; $chkExif.Margin = '3,8,3,3'

$status = New-Object System.Windows.Forms.Label
$status.AutoSize = $true; $status.ForeColor = $script:Clr.Sub; $status.Margin = '3,8,3,3'
$status.Text = 'Dosya/klasör ekleyin ya da pencereye sürükleyip bırakın.'

$opts.Controls.AddRange(@($lblMode, $cmbMode, $chkCreate, $chkModify, $chkExif, $status))
$opts.SetFlowBreak($chkModify, $true)
$opts.SetFlowBreak($chkExif, $true)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = '✓  İşaretlilere uygula'
$btnApply.Size = '240,50'; $btnApply.Anchor = 'Right'; $btnApply.Margin = '12,3,0,3'
Set-ButtonStyle $btnApply 'primary'
$btnApply.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 11.5)

$bottom.Controls.Add($opts, 0, 0)
$bottom.Controls.Add($btnApply, 1, 0)
$form.Controls.Add($gridHost); $form.Controls.Add($top); $form.Controls.Add($header); $form.Controls.Add($bottom)
$gridHost.BringToFront()

# ---------------------------------------------------------------- mantik
function Get-NewDate([string]$path) {
    $i = $script:Info[$path]
    switch ($cmbMode.SelectedIndex) {
        0 { if ($i.Exif) { return $i.Exif } else { return $i.Name } }
        1 { return $i.Name }
        2 { return $i.Exif }
    }
}
function Update-Row($row) {
    $p = $row.Cells['Yol'].Value
    $i = $script:Info[$p]
    if ($i.Phone) {
        $row.Cells['Olusturma'].Value = '(telefon)'
        $row.Cells['Degistirme'].Value = $i.Mtime.ToString($fmt)
    } else {
        $fi = New-Object IO.FileInfo($p)
        $row.Cells['Olusturma'].Value = $fi.CreationTime.ToString($fmt)
        $row.Cells['Degistirme'].Value = $fi.LastWriteTime.ToString($fmt)
    }
    $nd = Get-NewDate $p
    $row.Cells['Yeni'].Value = if ($nd) { $nd.ToString($fmt) } else { '' }
    if (-not $nd) { $row.Cells['Sec'].Value = $false; $row.DefaultCellStyle.ForeColor = Get-Col '#9CA3AF' }
    else { $row.DefaultCellStyle.ForeColor = [System.Drawing.Color]::Empty }
}
function Update-Status {
    $n = 0; $found = 0
    foreach ($r in $grid.Rows) { if ($r.Cells['Sec'].Value -eq $true) { $n++ }; if ($r.Cells['Yeni'].Value) { $found++ } }
    $status.Text = "$($grid.Rows.Count) dosya · $found tanesinde tarih bulundu · $n işaretli"
}
function Add-Paths([string[]]$paths) {
    $files = New-Object System.Collections.Generic.List[string]
    foreach ($p in $paths) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            Get-ChildItem -LiteralPath $p -Recurse -File -ErrorAction SilentlyContinue |
                Where-Object { $script:MediaExts -contains $_.Extension.ToLower() } |
                ForEach-Object { $files.Add($_.FullName) }
        } elseif (Test-Path -LiteralPath $p -PathType Leaf) { $files.Add($p) }
    }
    $form.Cursor = 'WaitCursor'; $grid.SuspendLayout()
    $k = 0; $skipped = 0
    foreach ($f in $files) {
        $k++
        if ($script:Info.ContainsKey($f)) { continue }
        $nm = Get-DateFromName $f
        $script:Info[$f] = @{ Name = $nm; DayOnly = $script:NameDayOnly; Exif = (Get-ExifDate $f) }
        if (Test-AlreadyCorrect $f) { $script:Info.Remove($f); $skipped++; continue }
        Add-InfoRow $f
        if ($k % 100 -eq 0) { $status.Text = "Okunuyor... $k / $($files.Count)"; [System.Windows.Forms.Application]::DoEvents() }
    }
    $grid.ResumeLayout(); $grid.Invalidate(); $form.Cursor = 'Default'
    Update-Status
    if ($skipped -gt 0) { $status.Text += " · $skipped dosya zaten doğru tarihte olduğu için eklenmedi" }
}
# Dosyanin su anki degistirme tarihi zaten yeni tarihse $true.
# Gun zaten dogruysa (saat farkli olsa da) dosya listeye alinmaz.
function Test-AlreadyCorrect([string]$key) {
    $i = $script:Info[$key]
    $nd = Get-NewDate $key
    if (-not $nd) { return $false }
    # "Icine tarih yaz" isaretliyse, icinde tarih olmayan JPG/video henuz bitmis sayilmaz
    # (Xiaomi galerisindeki "Cekim tarihi" bu bilgiden gelir).
    $ext = [IO.Path]::GetExtension($key).ToLower()
    if ($chkExif.Checked -and -not $i.Exif -and (($script:VideoExts -contains $ext) -or $ext -eq '.jpg' -or $ext -eq '.jpeg')) { return $false }
    $cur = if ($i.Phone) { $i.Mtime } else { [IO.File]::GetLastWriteTime($key) }
    if ([math]::Abs(($cur - $nd).TotalSeconds) -lt 2) { return $true }
    if ($cur.Date -eq $nd.Date) { return $true }   # ayni gun: saat farki onemsiz
    return $false
}
function Add-InfoRow([string]$key, [string]$prefix = '') {
    $i = $script:Info[$key]
    $adT = if ($i.Name) { $i.Name.ToString($fmt) } else { '-' }
    $ext = [IO.Path]::GetExtension($key).ToLower()
    $exT = if ($i.Exif) { $i.Exif.ToString($fmt) } elseif ($i.Phone -and (($script:VideoExts -contains $ext) -or $ext -eq '.jpg' -or $ext -eq '.jpeg')) { '? (uygularken okunur)' } else { '-' }
    # Sec, Dosya, Olusturma, Degistirme, AdTarih, ExifTarih, Yeni, Durum, Yol
    $idx = $grid.Rows.Add([object[]]@($true, ($prefix + [IO.Path]::GetFileName($key)), '', '', $adT, $exT, '', '', $key))
    Update-Row $grid.Rows[$idx]
}
function Set-Busy([bool]$busy) {
    $top.Enabled = -not $busy; $bottom.Enabled = -not $busy; $grid.Enabled = -not $busy
    $form.Cursor = if ($busy) { 'WaitCursor' } else { 'Default' }
}

# --- telefon klasoru secme penceresi
function Show-PhoneFolderDialog($folders) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = 'Telefondan klasör seçin'; $dlg.Size = New-Object System.Drawing.Size(680, 480)
    $dlg.StartPosition = 'CenterParent'; $dlg.Font = $form.Font; $dlg.Icon = $form.Icon; $dlg.BackColor = $script:Clr.Card; $dlg.MinimizeBox = $false; $dlg.MaximizeBox = $false
    $lay = New-Object System.Windows.Forms.TableLayoutPanel
    $lay.Dock = 'Fill'; $lay.Padding = '10,10,10,10'; $lay.ColumnCount = 1; $lay.RowCount = 5
    [void]$lay.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
    [void]$lay.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('Percent', 100)))
    [void]$lay.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
    [void]$lay.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
    [void]$lay.RowStyles.Add((New-Object System.Windows.Forms.RowStyle('AutoSize')))
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.AutoSize = $true; $lbl.Text = 'Taranacak klasörleri işaretleyin (alt klasörler dahil). Gizli klasörler (.Statuses, .thumbnails) atlanır.'
    $clb = New-Object System.Windows.Forms.CheckedListBox
    $clb.Dock = 'Fill'; $clb.CheckOnClick = $true; $clb.IntegralHeight = $false
    foreach ($f in $folders) { [void]$clb.Items.Add(('{0}   ({1} dosya)' -f $f.Path, $f.Count)) }
    $lbl2 = New-Object System.Windows.Forms.Label
    $lbl2.AutoSize = $true; $lbl2.Text = 'Listede olmayan bir klasör (isteğe bağlı), örn. /sdcard/DCIM/Facebook:'; $lbl2.Margin = '3,8,3,3'
    $txt = New-Object System.Windows.Forms.TextBox
    $txt.Dock = 'Fill'
    $btns = New-Object System.Windows.Forms.FlowLayoutPanel
    $btns.FlowDirection = 'RightToLeft'; $btns.AutoSize = $true; $btns.Dock = 'Fill'
    $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'Tara ve ekle'; $ok.Width = 130; $ok.Height = 34; $ok.DialogResult = 'OK'; Set-ButtonStyle $ok 'primary'
    $cancel = New-Object System.Windows.Forms.Button; $cancel.Text = 'Vazgeç'; $cancel.Width = 100; $cancel.Height = 34; $cancel.DialogResult = 'Cancel'; Set-ButtonStyle $cancel
    $btns.Controls.AddRange(@($ok, $cancel))
    $lay.Controls.Add($lbl, 0, 0); $lay.Controls.Add($clb, 0, 1); $lay.Controls.Add($lbl2, 0, 2); $lay.Controls.Add($txt, 0, 3); $lay.Controls.Add($btns, 0, 4)
    $dlg.Controls.Add($lay)
    $dlg.AcceptButton = $ok; $dlg.CancelButton = $cancel
    if ($dlg.ShowDialog($form) -ne 'OK') { return @() }
    $sel = @()
    foreach ($ix in $clb.CheckedIndices) { $sel += $folders[$ix].Path }
    $custom = $txt.Text.Trim().TrimEnd('/')
    if ($custom) { if ($custom -notlike '/*') { $custom = '/sdcard/' + $custom }; $sel += $custom }
    return $sel
}

function Add-PhoneFiles {
    Set-Busy $true
    try {
        $status.Text = 'Telefona bağlanılıyor...'; $status.Refresh()
        $err = Connect-Phone
        if ($err) { [Windows.Forms.MessageBox]::Show($err, 'Telefon', 'OK', 'Information') | Out-Null; return }
        $status.Text = 'Telefondaki klasörler okunuyor...'; $status.Refresh()
        $folders = @(Get-PhoneFolders)
        Set-Busy $false
        $dirs = @(Show-PhoneFolderDialog $folders)
        if ($dirs.Count -eq 0) { return }
        Set-Busy $true
        $status.Text = 'Telefon taranıyor... (çok dosya varsa birkaç dakika sürebilir)'; $status.Refresh()
        $list = Get-PhoneFiles $dirs
        $grid.SuspendLayout()
        $k = 0; $new = 0; $skipped = 0
        foreach ($f in $list) {
            $k++
            $key = 'adb:' + $f.Path
            if ($script:Info.ContainsKey($key)) { continue }
            $nm = Get-DateFromName $f.Path
            $script:Info[$key] = @{ Phone = $true; Dev = $f.Path; Mtime = $f.Mtime; Size = $f.Size; Name = $nm; DayOnly = $script:NameDayOnly; Exif = $f.Exif }
            if (Test-AlreadyCorrect $key) { $script:Info.Remove($key); $skipped++; continue }
            Add-InfoRow $key '📱 '
            $new++
            if ($k % 500 -eq 0) { $status.Text = "Listeye ekleniyor... $k / $($list.Count)"; [Windows.Forms.Application]::DoEvents() }
        }
        $grid.ResumeLayout(); $grid.Invalidate()
        Update-Status
        if ($skipped -gt 0) { $status.Text += " · $skipped dosya zaten doğru tarihte olduğu için eklenmedi" }
        if ($script:PhoneSkippedNoMedia -gt 0) { $status.Text += " · galeride görünmeyen (.nomedia) klasörlerdeki $($script:PhoneSkippedNoMedia) dosya atlandı" }
        if ($new -eq 0) {
            $m = 'Seçilen klasörlerde düzeltilecek fotoğraf/video bulunamadı.'
            if ($skipped -gt 0) { $m += "`n`n$skipped dosya zaten doğru tarihte." }
            [Windows.Forms.MessageBox]::Show($m) | Out-Null
        }
    } catch {
        [Windows.Forms.MessageBox]::Show("Telefonla iletişimde hata:`n$($_.Exception.Message)", 'Hata', 'OK', 'Error') | Out-Null
    } finally { Set-Busy $false; if (-not $status.Text.Contains('dosya ·')) { Update-Status } }
}

$btnFiles.Add_Click({
        $d = New-Object System.Windows.Forms.OpenFileDialog
        $d.Multiselect = $true; $d.Title = 'Dosyaları seçin'
        $d.Filter = 'Medya|*.jpg;*.jpeg;*.png;*.gif;*.webp;*.heic;*.mp4;*.mov;*.3gp|Tüm dosyalar|*.*'
        if ($d.ShowDialog() -eq 'OK') { Add-Paths $d.FileNames }
    })
$btnFolder.Add_Click({
        $d = New-Object System.Windows.Forms.FolderBrowserDialog
        $d.Description = 'Klasör seçin (alt klasörler dahil taranır)'
        if ($d.ShowDialog() -eq 'OK') { Add-Paths @($d.SelectedPath) }
    })
$btnPhone.Add_Click({ Add-PhoneFiles })
$grid.Add_DragEnter({ if ($_.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)) { $_.Effect = 'Copy' } })
$grid.Add_DragDrop({ Add-Paths ([string[]]$_.Data.GetData([Windows.Forms.DataFormats]::FileDrop)) })

function Set-AllChecks([bool]$v, [bool]$onlySelected = $false) {
    $grid.EndEdit()
    foreach ($r in $grid.Rows) {
        if ($onlySelected -and -not $r.Selected) { continue }
        $r.Cells['Sec'].Value = ($v -and [bool]$r.Cells['Yeni'].Value)
    }
    Update-Status
}
$btnAll.Add_Click({ Set-AllChecks $true })
$btnNone.Add_Click({ Set-AllChecks $false })
$btnMarkSel.Add_Click({
        $grid.EndEdit()
        foreach ($r in $grid.Rows) { $r.Cells['Sec'].Value = ($r.Selected -and [bool]$r.Cells['Yeni'].Value) }
        Update-Status
    })
$btnClear.Add_Click({ $grid.Rows.Clear(); $script:Info.Clear(); Update-Status })
$grid.Add_CurrentCellDirtyStateChanged({ if ($grid.IsCurrentCellDirty) { $grid.CommitEdit('CurrentCellChange') } })
$grid.Add_CellValueChanged({ if ($_.ColumnIndex -eq 0) { Update-Status } })
$grid.Add_UserDeletingRow({ $script:Info.Remove($_.Row.Cells['Yol'].Value) })
$cmbMode.Add_SelectedIndexChanged({ foreach ($r in $grid.Rows) { Update-Row $r }; Update-Status })

$btnApply.Add_Click({
        $grid.EndEdit()
        $rows = @($grid.Rows | Where-Object { $_.Cells['Sec'].Value -eq $true -and $_.Cells['Yeni'].Value })
        if ($rows.Count -eq 0) { [Windows.Forms.MessageBox]::Show('İşaretli ve tarihi bulunmuş dosya yok.') | Out-Null; return }
        if (-not $chkCreate.Checked -and -not $chkModify.Checked -and -not $chkExif.Checked) { return }
        $msg = "$($rows.Count) dosyanın tarihi değiştirilecek.`n`nEski tarihler bir kayıt dosyasına yazılacak, 'Geri al' ile geri dönebilirsiniz."
        if ($chkExif.Checked) { $msg += "`n`nDİKKAT: Fotoğraf/video içine tarih yazmak dosyanın içeriğini değiştirir ve geri alınamaz (görüntü ve ses kalitesi bozulmaz)." }
        $phoneRows = @($rows | Where-Object { $script:Info[$_.Cells['Yol'].Value].Phone })
        $pcRows = @($rows | Where-Object { -not $script:Info[$_.Cells['Yol'].Value].Phone })
        if ($phoneRows.Count -gt 0) {
            $msg += "`n`nTelefondaki $($phoneRows.Count) dosya USB üzerinden düzeltilecek; işlem bitene kadar kabloyu çıkarmayın."
            if ($chkExif.Checked) { $msg += " İçine tarih yazılacak dosyalar geçici olarak bilgisayara alınıp geri gönderilir (videolar çoksa uzun sürebilir)." }
        }
        if ([Windows.Forms.MessageBox]::Show($msg, 'Onay', 'OKCancel', 'Question') -ne 'OK') { return }

        $logDir = Join-Path $PSScriptRoot 'kayitlar'
        New-Item -ItemType Directory -Force -Path $logDir | Out-Null
        $logPath = Join-Path $logDir ("geri_al_{0}.csv" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
        $log = New-Object System.Collections.Generic.List[object]
        $ok = 0; $err = 0; $exifN = 0
        Set-Busy $true

        # ---- telefondaki dosyalar
        if ($phoneRows.Count -gt 0) {
            try {
                $cErr = Connect-Phone
                if ($cErr) { throw $cErr }
                $items = foreach ($r in $phoneRows) {
                    $k = $r.Cells['Yol'].Value; $inf = $script:Info[$k]
                    [pscustomobject]@{ Row = $r; Key = $k; Info = $inf; Dev = $inf.Dev; Date = (Get-NewDate $k); Note = ''; Kind = '' }
                }
                $items = @($items)
                foreach ($it in $items) { $log.Add([pscustomobject]@{ Yol = $it.Key; EskiOlusturma = ''; EskiDegistirme = $it.Info.Mtime.ToString('o') }) }
                $log | Export-Csv -LiteralPath $logPath -NoTypeInformation -Encoding UTF8   # yarida kalirsa da kayit olsun
                if ($chkExif.Checked) {
                    $cand = @($items | Where-Object {
                            $e = [IO.Path]::GetExtension($_.Dev).ToLower()
                            -not $_.Info.Exif -and (($script:VideoExts -contains $e) -or $e -eq '.jpg' -or $e -eq '.jpeg')
                        })
                    if ($cand.Count -gt 0) { $exifN += Invoke-PhoneWriteInside $cand $cmbMode.SelectedIndex $chkModify.Checked }
                }
                $touched = $null
                if ($chkModify.Checked) { $touched = Invoke-PhoneTouch $items }
                for ($x = 0; $x -lt $items.Count; $x++) {
                    $it = $items[$x]; $r = $it.Row
                    if ($touched -and -not $touched[$x]) {
                        $r.Cells['Durum'].Value = "Hata: telefonda tarih ayarlanamadı$($it.Note)"; $r.Cells['Durum'].Style.ForeColor = $script:Clr.Red; $err++
                    } else {
                        if ($touched) { $it.Info.Mtime = $it.Date }
                        $r.Cells['Durum'].Value = "Tamam$($it.Note)"; $r.Cells['Durum'].Style.ForeColor = $script:Clr.Green
                        $r.Cells['Sec'].Value = $false; $ok++
                    }
                    if ($it.Info.Exif) { $r.Cells['ExifTarih'].Value = $it.Info.Exif.ToString($fmt) }
                    Update-Row $r
                }
            } catch {
                foreach ($r in $phoneRows) { $r.Cells['Durum'].Value = "Hata: $($_.Exception.Message.Split("`n")[0])"; $r.Cells['Durum'].Style.ForeColor = $script:Clr.Red }
                $err += $phoneRows.Count
                [Windows.Forms.MessageBox]::Show("Telefon dosyaları işlenemedi:`n`n$($_.Exception.Message)", 'Telefon', 'OK', 'Warning') | Out-Null
            }
        }

        # ---- bilgisayardaki dosyalar
        foreach ($r in $pcRows) {
            $p = $r.Cells['Yol'].Value
            $nd = Get-NewDate $p
            try {
                $fi = New-Object IO.FileInfo($p)
                $log.Add([pscustomobject]@{ Yol = $p; EskiOlusturma = $fi.CreationTime.ToString('o'); EskiDegistirme = $fi.LastWriteTime.ToString('o') })
                $wasRO = $fi.IsReadOnly
                if ($wasRO) { $fi.IsReadOnly = $false }
                $note = ''
                if ($chkExif.Checked -and -not $script:Info[$p].Exif) {
                    $isVideo = $script:VideoExts -contains [IO.Path]::GetExtension($p).ToLower()
                    $res = if ($isVideo) { Set-VideoDate $p $nd } else { Add-ExifDate $p $nd }
                    if ($res -eq 'yazildi') {
                        $exifN++; $script:Info[$p].Exif = $nd; $r.Cells['ExifTarih'].Value = $nd.ToString($fmt)
                        $note = if ($isVideo) { ' +video tarihi' } else { ' +EXIF' }
                    }
                    elseif ($res -like 'hata*' -or $res -eq 'video-okunamadi') { $note = " (içine yazılamadı: $res)" }
                }
                if ($chkCreate.Checked) { [IO.File]::SetCreationTime($p, $nd) }
                if ($chkModify.Checked) { [IO.File]::SetLastWriteTime($p, $nd) }
                if ($wasRO) { (New-Object IO.FileInfo($p)).IsReadOnly = $true }
                $r.Cells['Durum'].Value = "Tamam$note"; $r.Cells['Durum'].Style.ForeColor = $script:Clr.Green
                $r.Cells['Sec'].Value = $false
                $ok++
            } catch {
                $r.Cells['Durum'].Value = "Hata: $($_.Exception.Message)"; $r.Cells['Durum'].Style.ForeColor = $script:Clr.Red
                $err++
            }
            Update-Row $r
            if (($ok + $err) % 50 -eq 0) { $status.Text = "Uygulanıyor... $($ok + $err) / $($rows.Count)"; [Windows.Forms.Application]::DoEvents() }
        }
        if ($log.Count -gt 0) { $log | Export-Csv -LiteralPath $logPath -NoTypeInformation -Encoding UTF8 }
        Set-Busy $false
        Update-Status
        [Windows.Forms.MessageBox]::Show("Bitti.`n`nBaşarılı: $ok`nHatalı: $err`nİçine tarih yazılan: $exifN`n`nGeri alma kaydı:`n$logPath") | Out-Null
    })

$btnUndo.Add_Click({
        $d = New-Object System.Windows.Forms.OpenFileDialog
        $d.Title = 'Geri alma kaydını seçin'; $d.Filter = 'Kayıt (*.csv)|*.csv'
        $d.InitialDirectory = Join-Path $PSScriptRoot 'kayitlar'
        if ($d.ShowDialog() -ne 'OK') { return }
        $items = Import-Csv -LiteralPath $d.FileName
        if ([Windows.Forms.MessageBox]::Show("$($items.Count) dosyanın tarihleri eski haline döndürülecek. Devam?", 'Geri al', 'OKCancel') -ne 'OK') { return }
        $ok = 0; $err = 0
        $phoneUndo = New-Object System.Collections.Generic.List[object]
        foreach ($it in $items) {
            if ($it.Yol -like 'adb:*') {
                $phoneUndo.Add([pscustomobject]@{ Key = $it.Yol; Dev = $it.Yol.Substring(4); Date = [datetime]::Parse($it.EskiDegistirme, $script:Inv, 'RoundtripKind') })
                continue
            }
            try {
                [IO.File]::SetCreationTime($it.Yol, [datetime]::Parse($it.EskiOlusturma, $script:Inv, 'RoundtripKind'))
                [IO.File]::SetLastWriteTime($it.Yol, [datetime]::Parse($it.EskiDegistirme, $script:Inv, 'RoundtripKind'))
                $ok++
            } catch { $err++ }
        }
        if ($phoneUndo.Count -gt 0) {
            Set-Busy $true
            try {
                $cErr = Connect-Phone
                if ($cErr) { throw $cErr }
                $res = Invoke-PhoneTouch $phoneUndo
                for ($x = 0; $x -lt $phoneUndo.Count; $x++) {
                    if ($res[$x]) { $ok++; if ($script:Info.ContainsKey($phoneUndo[$x].Key)) { $script:Info[$phoneUndo[$x].Key].Mtime = $phoneUndo[$x].Date } }
                    else { $err++ }
                }
            } catch {
                $err += $phoneUndo.Count
                [Windows.Forms.MessageBox]::Show("Telefondaki dosyalar geri alınamadı:`n`n$($_.Exception.Message)", 'Telefon', 'OK', 'Warning') | Out-Null
            } finally { Set-Busy $false }
        }
        foreach ($r in $grid.Rows) { Update-Row $r }
        Update-Status
        [Windows.Forms.MessageBox]::Show("Geri alındı: $ok`nHata: $err`n(Not: fotoğraf/video içine yazılan tarih geri alınmaz.)") | Out-Null
    })

$script:GuiUp = $true
$script:OnProgress = { param($t) $status.Text = $t; $status.Refresh() }
$script:StartArgs = @($args)
if ($script:StartArgs.Count -gt 0) { $form.Add_Shown({ Add-Paths $script:StartArgs }) }
[void]$form.ShowDialog()
