$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression,System.IO.Compression.FileSystem
$root=Split-Path $PSScriptRoot -Parent
$dist=Join-Path $root 'dist'
$exe=Join-Path $dist 'BlackPinkStudio.exe'
if(!(Test-Path -LiteralPath $exe)){throw 'Build BlackPink Studio first.'}
$manifest=Get-Content -Raw -Encoding UTF8 (Join-Path $root 'payload/profile.json')|ConvertFrom-Json
$profile=Join-Path $dist 'Mein-Setup.blackpink.json'
@{schema=1;product='BlackPink Studio';themeVariant=1;taskbarSide='right';autoHide=$true;
 components=@($manifest.components|Where-Object snapshot|ForEach-Object id)} |
 ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $profile -Encoding UTF8
$path=Join-Path $dist 'BlackPinkStudio-Portable.zip'
if(Test-Path -LiteralPath $path){Remove-Item -LiteralPath $path}
$zip=[IO.Compression.ZipFile]::Open($path,[IO.Compression.ZipArchiveMode]::Create)
try{
 $files=[ordered]@{
  'BlackPinkStudio.exe'=$exe
  'Mein-Setup.blackpink.json'=$profile
  'README-DE.md'=(Join-Path $root 'README.md')
  'THIRD-PARTY-NOTICES.md'=(Join-Path $root 'THIRD-PARTY-NOTICES.md')
 }
 foreach($license in Get-ChildItem (Join-Path $root 'licenses') -File){$files['licenses/'+$license.Name]=$license.FullName}
 foreach($entry in $files.GetEnumerator()){
  $null=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$entry.Value,$entry.Key,[IO.Compression.CompressionLevel]::Optimal)
 }
}finally{$zip.Dispose()}
Get-FileHash -LiteralPath $exe,$path,$profile | ForEach-Object {$_.Hash.ToLowerInvariant()+'  '+(Split-Path $_.Path -Leaf)} |
 Set-Content -LiteralPath (Join-Path $dist 'SHA256.txt') -Encoding ASCII
