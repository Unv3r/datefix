# Datefix Android uygulamasini Gradle'siz derler: aapt2 + javac + d8 + zipalign + apksigner
# Cikti: Datefix.apk (bu klasorde). Kurulum: adb install -r Datefix.apk
$ErrorActionPreference = 'Stop'
$sdk = "$env:LOCALAPPDATA\Android\Sdk"
$bt = (Get-ChildItem "$sdk\build-tools" | Sort-Object { [version]$_.Name } | Select-Object -Last 1).FullName
$jar = (Get-ChildItem "$sdk\platforms" | Sort-Object Name | Select-Object -Last 1).FullName + '\android.jar'
$env:JAVA_HOME = (Get-ChildItem 'C:\Program Files\Eclipse Adoptium' -Directory | Select-Object -First 1).FullName
$jbin = "$env:JAVA_HOME\bin"
$here = $PSScriptRoot
$out = Join-Path $here 'build'
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
New-Item -ItemType Directory -Force "$out\classes" | Out-Null

function Invoke-Step($exe, [string[]]$a) {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & $exe @a 2>&1 | ForEach-Object { "$_" }
    $ErrorActionPreference = $old
    if ($LASTEXITCODE -ne 0) { throw "$([IO.Path]::GetFileName($exe)) basarisiz ($LASTEXITCODE)" }
}

Invoke-Step "$bt\aapt2.exe" @('compile', '--dir', "$here\res", '-o', "$out\res.zip")
Invoke-Step "$bt\aapt2.exe" @('link', '-o', "$out\base.apk", '-I', $jar, '--manifest', "$here\AndroidManifest.xml",
    '--min-sdk-version', '30', '--target-sdk-version', '34', "$out\res.zip")

$src = @(Get-ChildItem "$here\src" -Recurse -Filter *.java | ForEach-Object FullName)
Invoke-Step "$jbin\javac.exe" (@('-encoding', 'UTF-8', '--release', '11', '-nowarn',
    '-classpath', $jar, '-d', "$out\classes") + $src)

$cls = @(Get-ChildItem "$out\classes" -Recurse -Filter *.class | ForEach-Object FullName)
Invoke-Step "$bt\d8.bat" (@('--release', '--lib', $jar, '--min-api', '30', '--output', $out) + $cls)

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::Open("$out\base.apk", 'Update')
[void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, "$out\classes.dex", 'classes.dex')
$z.Dispose()

Invoke-Step "$bt\zipalign.exe" @('-p', '-f', '4', "$out\base.apk", "$out\aligned.apk")

$ks = Join-Path $here 'datefix.keystore'
if (-not $env:DATEFIX_KS_PASS) { $env:DATEFIX_KS_PASS = 'android' }   # kendi anahtariniz icin bu degiskeni ayarlayin
if (-not (Test-Path $ks)) {
    Invoke-Step "$jbin\keytool.exe" @('-genkeypair', '-keystore', $ks, '-storepass', $env:DATEFIX_KS_PASS, '-keypass', $env:DATEFIX_KS_PASS,
        '-alias', 'datefix', '-keyalg', 'RSA', '-keysize', '2048', '-validity', '10000', '-dname', 'CN=Datefix')
}
Invoke-Step "$bt\apksigner.bat" @('sign', '--ks', $ks, '--ks-pass', 'env:DATEFIX_KS_PASS', '--out', "$here\Datefix.apk", "$out\aligned.apk")
Write-Host "Hazir: $here\Datefix.apk"
