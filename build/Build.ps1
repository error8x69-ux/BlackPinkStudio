param([switch]$NoPackage)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
$root=Split-Path $PSScriptRoot -Parent;$payload=Join-Path $root 'payload';$dist=Join-Path $root 'dist'
foreach($folder in @($dist,(Join-Path $root 'build'))){$null=New-Item -ItemType Directory -Path $folder -Force}
$csc=Join-Path $env:windir 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
& (Join-Path $PSScriptRoot 'New-Artwork.ps1') -Assets (Join-Path $payload 'assets')
$asm=Join-Path $payload 'assets/jd/asm-9.7.1.jar'
$asmHash='8cadd43ac5eb6d09de05faecca38b917a040bb9139c7edeB4cc81c740b713281'
if(!(Test-Path -LiteralPath $asm)){
 $temp=$asm+'.part'
 try{
  Invoke-WebRequest -UseBasicParsing -Uri 'https://repo.maven.apache.org/maven2/org/ow2/asm/asm/9.7.1/asm-9.7.1.jar' -OutFile $temp
  if((Get-FileHash -LiteralPath $temp).Hash -ne $asmHash){throw 'ASM package hash mismatch.'}
  Move-Item -LiteralPath $temp -Destination $asm
 }finally{if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp}}
}
if((Get-FileHash -LiteralPath $asm).Hash -ne $asmHash){throw 'ASM package hash mismatch.'}
$javac=if($env:JAVA_HOME -and (Test-Path -LiteralPath (Join-Path $env:JAVA_HOME 'bin/javac.exe'))){Join-Path $env:JAVA_HOME 'bin/javac.exe'}else{(Get-Command javac.exe -ErrorAction Stop).Source}
$jdAssets=Join-Path $payload 'assets/jd'
$patchTools=Join-Path $jdAssets 'patch-tools'
[IO.Directory]::CreateDirectory($patchTools)|Out-Null
& $javac --release 11 -cp $asm -d $patchTools (Join-Path $jdAssets 'PatchProgress.java') (Join-Path $jdAssets 'PatchDividers.java')
if($LASTEXITCODE){throw 'JDownloader patch tool compilation failed.'}
$helperFolder=Join-Path $payload 'assets/helpers'
[IO.Directory]::CreateDirectory($helperFolder)|Out-Null
$oldHelper=Join-Path $helperFolder 'BlackPinkCaptionColors.exe'
if(Test-Path -LiteralPath $oldHelper){Remove-Item -LiteralPath $oldHelper}
& $csc /nologo /target:winexe /platform:x64 /optimize+ /r:System.Windows.Forms.dll ('/out:'+(Join-Path $helperFolder 'PinkWindowChrome.exe')) (Join-Path $root 'src/CaptionColors.cs') (Join-Path $root 'src/Native.cs')
if($LASTEXITCODE){throw 'Caption tool compilation failed.'}
foreach($name in @('Native.cs','PeResources.cs','Studio.xaml','WindowsSearchScope.cs')){Copy-Item -LiteralPath (Join-Path $root ('src/'+$name)) -Destination (Join-Path $payload $name) -Force}
$engine=Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $root 'src/Engine.ps1')
$engine=[regex]::Replace($engine,'Get-Content -Raw(?! -Encoding)','Get-Content -Raw -Encoding UTF8')
[IO.File]::WriteAllText((Join-Path $payload 'Engine.ps1'),$engine,[Text.UTF8Encoding]::new($true))
$profilePath=Join-Path $payload 'profile.json';$profile=Get-Content -Raw -Encoding UTF8 $profilePath|ConvertFrom-Json
$savedDependencies=@($profile.dependencies)
$profile.dependencies=@(
 @{name='Windhawk';version='2.0.0-beta.1';file='installers/windhawk_setup_offline.exe';source='https://github.com/ramensoftware/windhawk/releases/download/2.0.0-beta.1/windhawk_setup_offline.exe'},
 @{name='ExplorerPatcher';version='26100.9711.71.3';file='installers/ep_setup.exe';source='https://github.com/valinet/ExplorerPatcher/releases/download/26100.9711.71.3/ep_setup.exe'}
)
foreach($dep in $profile.dependencies){$installer=Join-Path $payload $dep.file;if(Test-Path -LiteralPath $installer){$dep.sha256=(Get-FileHash -LiteralPath $installer).Hash.ToLowerInvariant()}else{$saved=$savedDependencies|Where-Object {$_.file -eq $dep.file -and $_.source -eq $dep.source}|Select-Object -First 1;if(!$saved -or $saved.sha256 -notmatch '^[a-fA-F0-9]{64}$'){throw ('Missing installer or pinned hash: '+$dep.file)};$dep.sha256=$saved.sha256}}
$profile|ConvertTo-Json -Depth 50|Set-Content -LiteralPath $profilePath -Encoding UTF8
Copy-Item -LiteralPath (Join-Path $root 'THIRD-PARTY-NOTICES.md') -Destination $payload -Force
$licenseFolder=Join-Path $payload 'licenses'
[IO.Directory]::CreateDirectory($licenseFolder)|Out-Null
Copy-Item -Path (Join-Path $root 'licenses/*.txt') -Destination $licenseFolder -Force
$integrity=@(foreach($f in Get-ChildItem -LiteralPath $payload -Recurse -File){$relative=$f.FullName.Substring($payload.Length).TrimStart('\').Replace('\','/');if($relative -eq 'integrity.json' -or $relative.StartsWith('installers/')){continue};@{path=$relative;sha256=(Get-FileHash -LiteralPath $f.FullName).Hash.ToLowerInvariant();bytes=$f.Length}})
$integrity|ConvertTo-Json -Depth 5|Set-Content -LiteralPath (Join-Path $payload 'integrity.json') -Encoding UTF8
if($NoPackage){Write-Output 'Payload staged and hashed.';exit 0}
$zip=Join-Path $root 'build/payload.zip';if(Test-Path -LiteralPath $zip){Remove-Item -LiteralPath $zip}
$archive=[IO.Compression.ZipFile]::Open($zip,[IO.Compression.ZipArchiveMode]::Create)
try{foreach($file in Get-ChildItem -LiteralPath $payload -Recurse -File){$relative=$file.FullName.Substring($payload.Length).TrimStart('\').Replace('\','/');if($relative.StartsWith('installers/')){continue};$null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$relative,[IO.Compression.CompressionLevel]::Optimal)}}finally{$archive.Dispose()}
$hash=(Get-FileHash -LiteralPath $zip).Hash.ToLowerInvariant()
[IO.File]::WriteAllText((Join-Path $root 'build/BuildInfo.cs'),('static class BuildInfo {public const string PayloadHash="'+$hash+'";}'))
$exe=Join-Path $dist 'BlackPinkStudio.exe';$wpf=Join-Path $env:windir 'Microsoft.NET/Framework64/v4.0.30319/WPF'
& $csc /nologo /target:winexe /platform:x64 /optimize+ /utf8output ('/out:'+$exe) /r:System.Windows.Forms.dll /r:System.Web.Extensions.dll /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:System.Xaml.dll ('/r:'+(Join-Path $wpf 'PresentationCore.dll')) ('/r:'+(Join-Path $wpf 'PresentationFramework.dll')) ('/r:'+(Join-Path $wpf 'WindowsBase.dll')) ('/resource:'+$zip+',blackpink.payload') (Join-Path $root 'src/Studio.cs') (Join-Path $root 'build/BuildInfo.cs')
if($LASTEXITCODE -ne 0){throw 'Setup compilation failed.'}
Get-FileHash -LiteralPath $exe | ForEach-Object {$_.Hash.ToLowerInvariant()+'  BlackPinkStudio.exe'} | Set-Content -LiteralPath (Join-Path $dist 'SHA256.txt') -Encoding ASCII
Write-Output ('Built '+$exe+' ('+(Get-Item $exe).Length+' bytes)')
