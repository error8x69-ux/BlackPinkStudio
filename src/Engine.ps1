param([ValidateSet('Plan','Apply','Rollback','SelfTest')][string]$Mode='Plan',[string]$RequestPath,[string]$StatusPath)
$env:PSModulePath=(Join-Path $env:windir 'System32\WindowsPowerShell\v1.0\Modules')+';'+(Join-Path $env:ProgramFiles 'WindowsPowerShell\Modules')
try{[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false);$OutputEncoding=[Text.UTF8Encoding]::new($false)}catch{}
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -LiteralPath (Join-Path $PSScriptRoot 'Native.cs')
Add-Type -LiteralPath (Join-Path $PSScriptRoot 'PeResources.cs')
$script:Package=$PSScriptRoot
$script:Profile=Get-Content -Raw -LiteralPath (Join-Path $Package 'profile.json') | ConvertFrom-Json
$script:Request=$null
if($RequestPath){$script:Request=Get-Content -Raw -LiteralPath $RequestPath | ConvertFrom-Json}
$script:Sandbox=$false
if($Request -and $Request.PSObject.Properties['sandboxRoot'] -and $Request.sandboxRoot){$script:Sandbox=$true;$script:SandboxRoot=[IO.Path]::GetFullPath([string]$Request.sandboxRoot)}
$script:Data=Join-Path $env:LOCALAPPDATA 'BlackPinkStudio'
if($Sandbox){$script:Data=Join-Path $SandboxRoot 'installed'}
$script:BackupRoot=Join-Path $Data 'Backups'
$script:AssetRoot=Join-Path $Data 'Assets'
$script:Status=@{state='running';message='Vorbereitung';completed=0;total=0;rows=@();log=@();backup='';restart=$false}
$script:Journal=$null;$script:RunFolder=$null;$script:Cli=$null

function Save-Json($value,[string]$path){$parent=Split-Path $path -Parent;if($parent){[IO.Directory]::CreateDirectory($parent)|Out-Null};$tmp=$path+'.tmp';$json=$value|ConvertTo-Json -Depth 60;[IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($false));Move-Item -LiteralPath $tmp -Destination $path -Force}
function Publish([string]$message){$script:Status.message=$message;if($StatusPath){Save-Json $Status $StatusPath}}
function Log([string]$text){$script:Status.log+=((Get-Date).ToString('HH:mm:ss')+' '+$text);if($RunFolder){Add-Content -LiteralPath (Join-Path $RunFolder 'setup.log') -Value $text -Encoding UTF8};Publish $text}
function Safe-Child([string]$root,[string]$relative){
 if([IO.Path]::IsPathRooted($relative)){throw 'Absoluter Paketpfad ist nicht erlaubt.'}
 $base=[IO.Path]::GetFullPath($root).TrimEnd('\')+'\';$full=[IO.Path]::GetFullPath((Join-Path $root $relative))
 if(!$full.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)){throw 'Pfad verlässt den erlaubten Ordner.'};return $full
}
function Asset([string]$relative){return Safe-Child $Package $relative}
function Hash([string]$file){$sha=[Security.Cryptography.SHA256]::Create();$stream=[IO.File]::OpenRead($file);try{return ([BitConverter]::ToString($sha.ComputeHash($stream))).Replace('-','').ToLowerInvariant()}finally{$stream.Dispose();$sha.Dispose()}}
function Hash-Bytes([byte[]]$bytes){$h=[Security.Cryptography.SHA256]::Create();try{return ([BitConverter]::ToString($h.ComputeHash($bytes))).Replace('-','').ToLowerInvariant()}finally{$h.Dispose()}}
function Check-Integrity {
 $list=Get-Content -Raw -LiteralPath (Asset 'integrity.json') | ConvertFrom-Json
 foreach($f in $list){$file=Asset $f.path;if(!(Test-Path -LiteralPath $file -PathType Leaf) -or (Hash $file) -ne $f.sha256){throw ('Paketdatei fehlt oder wurde verändert: '+$f.path)}}
}
function Resolve-Tokens([string]$value){
 $value=$value.Replace('@@ICONS@@',(Join-Path $AssetRoot 'icons')).Replace('@@USERPROFILE@@',$env:USERPROFILE)
 return $value.Replace('@@PROGRAMFILES@@',$env:ProgramFiles).Replace('@@PROGRAMFILESX86@@',[Environment]::GetFolderPath('ProgramFilesX86'))
}
function Resolve-SettingsJson([string]$json){
 $settings=$json|ConvertFrom-Json
 foreach($property in $settings.PSObject.Properties){if($property.Value -is [string]){$property.Value=Resolve-Tokens $property.Value}}
 return ($settings|ConvertTo-Json -Depth 40)
}
function Find-Cli {foreach($p in @((Join-Path $env:ProgramFiles 'Windhawk/windhawk-cli.exe'),(Join-Path ${env:ProgramFiles(x86)} 'Windhawk/windhawk-cli.exe'))){if(Test-Path -LiteralPath $p){return $p}};return $null}
function Cli-Json([string[]]$arguments){
 $savedPreference=$ErrorActionPreference
 try {
  # Windows PowerShell 5 treats redirected native stderr as an error record.
  # Windhawk writes normal progress there and its JSON response to stdout.
  $ErrorActionPreference='Continue'
  $output=@(& $script:Cli @arguments 2>&1)
  $code=$LASTEXITCODE
 } finally {$ErrorActionPreference=$savedPreference}
 $stdout=@($output | Where-Object {$_ -is [string]})
 try {$obj=($stdout -join [Environment]::NewLine)|ConvertFrom-Json}
 catch {throw ('Windhawk (Code '+$code+'): '+($output -join [Environment]::NewLine))}
 if($code -ne 0 -or !$obj.success){
  $message=if($obj -and $obj.PSObject.Properties['error'] -and $obj.error){$obj.error.message}else{'Keine erfolgreiche JSON-Antwort.'}
  $details=($output -join [Environment]::NewLine)
  if($RunFolder){Add-Content -LiteralPath (Join-Path $RunFolder 'setup.log') -Value $details -Encoding UTF8}
  throw ('Windhawk (Code '+$code+'): '+$message)
 }
 return $obj.data
}
function Installed-Mods {if(!$script:Cli){return @()};return @( (Cli-Json @('mod','list','--json')).mods )}
function Installed-Product([string]$pattern){foreach($path in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall','HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall')){foreach($key in Get-ChildItem -LiteralPath $path -ErrorAction SilentlyContinue){$p=Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction SilentlyContinue;if($p -and $p.PSObject.Properties['DisplayName'] -and $p.DisplayName -match $pattern){return $p}}};return $null}
function Find-Jd {
 if($Sandbox){$p=Join-Path $SandboxRoot 'JDownloader';if(Test-Path -LiteralPath (Join-Path $p 'Core.jar')){return $p};return $null}
 if($Request -and $Request.PSObject.Properties['jdownloaderPath'] -and $Request.jdownloaderPath){$p=[IO.Path]::GetFullPath([string]$Request.jdownloaderPath);if(Test-Path -LiteralPath (Join-Path $p 'Core.jar')){return $p};return $null}
 foreach($p in @((Join-Path $env:LOCALAPPDATA 'JDownloader 2'),(Join-Path $env:LOCALAPPDATA 'JDownloader 2.0'),(Join-Path $env:ProgramFiles 'JDownloader 2'),(Join-Path ${env:ProgramFiles(x86)} 'JDownloader 2'))){if(Test-Path -LiteralPath (Join-Path $p 'Core.jar')){return $p}}
 $product=Installed-Product '^JDownloader';if($product -and $product.PSObject.Properties['InstallLocation'] -and $product.InstallLocation -and (Test-Path -LiteralPath (Join-Path $product.InstallLocation 'Core.jar'))){return $product.InstallLocation};return $null
}
function Zip-Hash($zip,[string]$name){$e=$zip.GetEntry($name);if(!$e){return $null};$m=[IO.MemoryStream]::new();$s=$e.Open();try{$s.CopyTo($m);return Hash-Bytes $m.ToArray()}finally{$s.Dispose();$m.Dispose()}}
function Jd-ThemeJar([string]$folder){return (Join-Path $folder 'libs/laf/syntheticaBlackEye.jar')}
function Jd-ExtensionsFile([string]$folder){return (Join-Path $folder 'update/versioninfo/JD/extensions.installed.json')}
function Get-JdExtensions([string]$folder){
 $file=Jd-ExtensionsFile $folder
 if(Test-Path -LiteralPath $file){
  foreach($id in (Get-Content -Raw -LiteralPath $file | ConvertFrom-Json)){[string]$id}
 }
}
function Test-JdBlackEyeInstalled([string]$folder){
 return ((Test-Path -LiteralPath (Jd-ThemeJar $folder) -PathType Leaf) -and (@(Get-JdExtensions $folder) -contains 'synthetica-themes'))
}
function Test-JdRunning([string]$folder){
 if($Sandbox){return $false}
 return @(Get-CimInstance Win32_Process -Filter "Name='JDownloader2.exe' OR Name='java.exe' OR Name='javaw.exe'" | Where-Object {
  $_.ExecutablePath -like ($folder+'\*') -or $_.CommandLine -match '(?i)[\\/\s"]JDownloader\.jar(?=["\s]|$)'
 }).Count -gt 0
}
function Check-JdPatchJar([string]$file,$patches){
 $zip=[IO.Compression.ZipFile]::OpenRead($file)
 try{
  if(@($zip.Entries|Where-Object FullName -Match '^META-INF/[^/]+\.(SF|RSA|DSA|EC)$').Count){return ('Signierte JAR wird nicht verändert: '+(Split-Path $file -Leaf))}
  foreach($patch in $patches){
   $allowed=@($patch.before,$patch.after)
   if($patch.PSObject.Properties['vendorBefore']){$allowed+=$patch.vendorBefore}
   if((Zip-Hash $zip $patch.entry) -notin $allowed){return ('Andere JDownloader-Version: '+$patch.entry)}
  }
 }finally{$zip.Dispose()}
}
function Check-JdPatches([string]$folder){
 try{
 $patches=Get-Content -Raw -LiteralPath (Asset 'assets/jd/patches.json')|ConvertFrom-Json
 foreach($group in $patches|Group-Object jar){
  $file=Safe-Child $folder $group.Name
  if(!(Test-Path -LiteralPath $file)){if($file -eq (Jd-ThemeJar $folder)){continue};return ('Fehlende Datei: '+$group.Name)}
  $problem=Check-JdPatchJar $file $group.Group
  if($problem){return $problem}
 }
 return ''
 }catch{return ('JDownloader-Dateien konnten nicht geprüft werden: '+$_.Exception.Message)}
}
function Current-Build {if($Sandbox){return [int]$Profile.windows.build};return [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber}
function Make-Plan {
 $build=Current-Build;$arch='X86';$nativeArch=[Environment]::GetEnvironmentVariable('PROCESSOR_ARCHITECTURE','Machine');if($nativeArch -eq 'AMD64'){$arch='X64'}elseif($nativeArch -eq 'ARM64'){$arch='Arm64'}
 $jd=Find-Jd;$jdError='';$jdRunning=$false
 if($jd){$jdError=Check-JdPatches $jd;$jdRunning=Test-JdRunning $jd}
 $rows=@()
 foreach($c in $Profile.components){$ok=$true;$reason='Bereit';$warning=''
  if(!$Sandbox -and ($build -lt 22000 -or $arch -ne 'X64')){$ok=$false;$reason='Benötigt Windows 11 x64.'}
  if($c.id -eq 'explorer-classic' -and ($build -lt 26100 -or $build -gt [int]$Profile.windows.build)){$ok=$false;$reason='Für diese Windows-Version kein geprüfter ExplorerPatcher enthalten.'}
  if($c.id -eq 'taskmanager' -and !$Sandbox){$v=[Diagnostics.FileVersionInfo]::GetVersionInfo("$env:windir\System32\Taskmgr.exe").FileVersion;if($v -ne $Profile.taskmgrVersion){$ok=$false;$reason='Task-Manager-Version passt nicht zu den gesicherten Hooks. Windows aktualisieren und erneut prüfen.'}}
  if($c.id -like 'jd-*'){if(!$jd){$ok=$false;$reason='JDownloader nicht gefunden. Ordner auswählen oder JDownloader zuerst installieren.'}elseif($c.id -eq 'jd-progress' -and $jdError){$ok=$false;$reason=$jdError}}
  if($c.id -like 'jd-*' -and $ok -and $jdRunning){$ok=$false;$reason='JDownloader normal schließen und erneut prüfen.'}
  if($c.id -eq 'mpc-icon' -and !$Sandbox -and !(Find-Mpc)){$ok=$false;$reason='MPC-HC x64 ist auf diesem PC nicht installiert.'}
  if($c.id -eq 'search-exclusions'){
   $reason='Optional. Ordner unter Profile festlegen.'
   if(!$Sandbox){if(!$Request -or !$Request.PSObject.Properties['searchFolder'] -or !$Request.searchFolder -or !(Test-Path -LiteralPath $Request.searchFolder -PathType Container)){$ok=$false;$reason='Unter Profile einen vorhandenen Ordner wählen und erneut prüfen.'}elseif((Get-Service WSearch -ErrorAction SilentlyContinue).Status -ne 'Running'){$ok=$false;$reason='Windows Search muss laufen.'}}
  }
  if($c.id -like 'jd-*' -and $ok -and !$Sandbox -and !(Test-JdBlackEyeInstalled $jd)){
   if(!(Test-Path -LiteralPath (Join-Path $jd 'JDownloader.jar') -PathType Leaf) -or !(Find-JdJava $jd)){
    $ok=$false;$reason='Für die BlackEye-Installation werden JDownloader.jar und eine Java-Laufzeit benötigt.'
   }else{$warning='Studio lädt BlackEye automatisch über den JDownloader-Updater nach. Internetverbindung erforderlich.'}
  }
  $snapshot=$false;if($c.PSObject.Properties['snapshot']){$snapshot=[bool]$c.snapshot}
  $rows+=@{id=$c.id;name=$c.name;description=$c.description;default=[bool]$c.default;snapshot=$snapshot;available=$ok;status=$reason;warning=$warning}
 }
 return @{product=$Profile.product;version=$Profile.version;build=$build;architecture=$arch;windhawk=[bool](Find-Cli);jdownloader=$jd;rows=$rows;backupRoot=$BackupRoot}
}
function Save-Journal {Save-Json $Journal (Join-Path $RunFolder 'journal.json')}
function Record($entry){$script:Journal.actions+=,$entry;Save-Journal}
function Backup-File([string]$path,[bool]$system=$false){
 $path=[IO.Path]::GetFullPath($path);$exists=Test-Path -LiteralPath $path -PathType Leaf;$backup='';$acl=''
 if($exists){$backup=Join-Path $RunFolder ('files/'+[guid]::NewGuid().ToString('N')+'.bak');[IO.Directory]::CreateDirectory((Split-Path $backup))|Out-Null;Copy-Item -LiteralPath $path -Destination $backup;if($system){$acl=(Get-Acl -LiteralPath $path).Sddl}}
 $beforeHash=$null;if($exists){$beforeHash=Hash $path}
 $entry=@{kind='file';path=$path;existed=$exists;backup=$backup;system=$system;acl=$acl;beforeHash=$beforeHash;afterHash=$null};Record $entry;return $entry
}
function Put-File([string]$source,[string]$target){$record=Backup-File $target;[IO.Directory]::CreateDirectory((Split-Path $target -Parent))|Out-Null;Copy-Item -LiteralPath $source -Destination $target -Force;$record.afterHash=Hash $target;Save-Journal}
function Write-Text([string]$path,[string]$text){$record=Backup-File $path;[IO.Directory]::CreateDirectory((Split-Path $path -Parent))|Out-Null;[IO.File]::WriteAllText($path,$text,[Text.UTF8Encoding]::new($false));$record.afterHash=Hash $path;Save-Journal}
function Set-JsonValues([string]$path,$values){
 $fileExists=Test-Path -LiteralPath $path;$map=@{}
 if($fileExists){$data=Get-Content -Raw -Encoding UTF8 -LiteralPath $path|ConvertFrom-Json;foreach($p in $data.PSObject.Properties){$map[$p.Name]=$p.Value}}
 foreach($p in $values.PSObject.Properties){Record @{kind='jsonValue';path=$path;name=$p.Name;existed=$map.ContainsKey($p.Name);value=$map[$p.Name];createdFile=(!$fileExists)};$map[$p.Name]=$p.Value}
 Save-Json $map $path
}
function Set-Registry($entry){
 if($Sandbox){$file=Join-Path $Data ('registry/'+($entry.path -replace '[^a-zA-Z0-9]','_')+'_'+($entry.name -replace '[^a-zA-Z0-9]','_')+'.json');Write-Text $file ($entry|ConvertTo-Json -Depth 10);return}
 $key=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey([string]$entry.path)
 try{
  $exists=$key.GetValueNames() -contains [string]$entry.name;$kind='String';$old=$null
  if($exists){$kind=$key.GetValueKind($entry.name).ToString();$old=$key.GetValue($entry.name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames);if($kind -eq 'Binary'){$old=[Convert]::ToBase64String($old)}}
  Record @{kind='registry';path=$entry.path;name=$entry.name;existed=$exists;valueKind=$kind;value=$old}
  $value=$entry.value
  switch($entry.kind){'Binary'{$value=[Convert]::FromBase64String([string]$value)}'DWord'{$value=[BpsNative]::Dword([long]$value)}'QWord'{$value=[long]$value}}
  $key.SetValue([string]$entry.name,$value,[Microsoft.Win32.RegistryValueKind]::$($entry.kind))
 }finally{$key.Close()}
}
function Copy-Assets {
 foreach($f in Get-ChildItem -LiteralPath (Asset 'assets/icons') -File){Put-File $f.FullName (Join-Path $AssetRoot ('icons/'+$f.Name))}
}
function Dependency-Path([string]$name){
 $dep=@($Profile.dependencies|Where-Object {([IO.Path]::GetFileName($_.file)) -eq $name})|Select-Object -First 1
 if(!$dep){throw ('Unbekannte Voraussetzung: '+$name)}
 $candidates=@((Asset $dep.file))
 if($Request.PSObject.Properties['toolFolder'] -and $Request.toolFolder){$candidates+=@((Join-Path $Request.toolFolder ('Offline/installers/'+$name)),(Join-Path $Request.toolFolder ('installers/'+$name)))}
 $cache=Join-Path $Data ('Downloads/'+$name);$candidates+=$cache
 foreach($candidate in $candidates){if(Test-Path -LiteralPath $candidate){if((Hash $candidate) -ne $dep.sha256){throw ('Prüfsumme der Voraussetzung stimmt nicht: '+$name)};return $candidate}}
 [IO.Directory]::CreateDirectory((Split-Path $cache))|Out-Null;$temp=$cache+'.part'
 Log ('Lade Voraussetzung von GitHub: '+$dep.name)
 # Use the Windows HTTP client without PowerShell's per-chunk progress rendering.
 $curl=Join-Path $env:windir 'System32/curl.exe'
 $previousPreference=$ErrorActionPreference
 try{
  $ErrorActionPreference='Continue'
  $download=@(& $curl --fail --location --silent --show-error --retry 2 --connect-timeout 20 --speed-limit 1024 --speed-time 45 --max-time 300 --output $temp $dep.source 2>&1)
  $exit=$LASTEXITCODE
 }finally{$ErrorActionPreference=$previousPreference}
 if($exit -ne 0){
  if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Force}
  throw ('Download von '+$dep.name+' fehlgeschlagen: '+($download -join ' '))
 }
  if((Hash $temp) -ne $dep.sha256){Remove-Item -LiteralPath $temp -Force;throw ('Download-Prüfsumme stimmt nicht: '+$name)}
 Move-Item -LiteralPath $temp -Destination $cache -Force;return $cache
}
function Run-Installer([string]$name,[string]$arguments){
 $installer=Dependency-Path $name;Log ('Installiere Voraussetzung: '+$name)
 $p=Start-Process -FilePath $installer -ArgumentList $arguments -WindowStyle Hidden -PassThru -Wait
 if($p.ExitCode -notin @(0,1641,3010)){throw ('Installer '+$name+' fehlgeschlagen: '+$p.ExitCode)}
 Record @{kind='dependency';name=$name;note='Voraussetzung bleibt bei Design-Rücknahme installiert.'}
}
function Find-WindhawkCompiler([string]$cli){
 $folder=Split-Path $cli
 $setting=Select-String -LiteralPath (Join-Path $folder 'windhawk.ini') -Pattern '^\s*CompilerPath\s*=\s*(.+?)\s*$' |
  Select-Object -First 1
 if(!$setting){return}
 $path=[Environment]::ExpandEnvironmentVariables($setting.Matches[0].Groups[1].Value.Trim())
 if(![IO.Path]::IsPathRooted($path)){$path=Join-Path $folder $path}
 $compiler=Join-Path $path 'bin/clang++.exe'
 if(Test-Path -LiteralPath $compiler -PathType Leaf){return $compiler}
}
function Ensure-Windhawk {
 if($Sandbox -or $Cli){return}
 $script:Cli=Find-Cli
 if(!$Cli){Run-Installer 'windhawk_setup_offline.exe' '/S /STANDARD /DEVTOOLS';$script:Cli=Find-Cli}
 if(!$Cli){throw 'Windhawk 2 mit CLI wurde nicht gefunden.'}
 $v=[Diagnostics.FileVersionInfo]::GetVersionInfo($Cli).FileMajorPart
 if($v -lt 2){throw 'Bitte Windhawk 2 oder neuer installieren.'}
 if(!(Find-WindhawkCompiler $Cli)){
  $version=& $Cli --version
  $pinned=($Profile.dependencies|Where-Object name -eq 'Windhawk').version
  if(($version -join ' ') -match ('\b'+[regex]::Escape($pinned)+'$') -and (Split-Path $Cli) -eq (Join-Path $env:ProgramFiles 'Windhawk')){
   Run-Installer 'windhawk_setup_offline.exe' '/S /STANDARD /AUTO_REINSTALL /DEVTOOLS'
  }
  if(!(Find-WindhawkCompiler $Cli)){throw 'Die Windhawk-Entwicklertools fehlen. Installiere sie für deine Windhawk-Version und versuche es erneut.'}
 }
}
function Save-Mod([string]$id,$existing){
 if(!$existing){Record @{kind='newMod';id=$id};return}
 $source=Join-Path $RunFolder ('mods/'+($id -replace '[^a-zA-Z0-9@.-]','_')+'.wh.cpp');[IO.Directory]::CreateDirectory((Split-Path $source))|Out-Null
 Copy-Item -LiteralPath (Join-Path $env:ProgramData ('Windhawk/ModsSource/'+$id+'.wh.cpp')) -Destination $source
 $settings=Cli-Json @('mod','settings','get',$id,'--json')
 Record @{kind='oldMod';id=$id;source=$source;settings=$settings.settings;config=$existing.config}
}
function Install-ComponentMods([string]$component){
 $selected=@($Profile.mods|Where-Object component -eq $component);if(!$selected.Count){return}
 if($Sandbox){Write-Text (Join-Path $Data ('mods/'+$component+'.json')) ($selected|ConvertTo-Json -Depth 20);return}
 Ensure-Windhawk
 foreach($mod in $selected){
  $all=Installed-Mods;$original=@($all|Where-Object id -eq $mod.originalId)|Select-Object -First 1
  $existing=@($all|Where-Object id -eq $mod.id)|Select-Object -First 1
  Save-Mod $mod.id $existing
  $source=Resolve-Tokens (Get-Content -Raw -LiteralPath (Asset $mod.source))
  $sourcePath=Join-Path $RunFolder ('stage/'+($mod.id -replace '@','-')+'.wh.cpp');[IO.Directory]::CreateDirectory((Split-Path $sourcePath))|Out-Null;[IO.File]::WriteAllText($sourcePath,$source,[Text.UTF8Encoding]::new($false))
  Log ('Kompiliere '+$mod.originalId)
  $null=Cli-Json @('mod','install','--file',$sourcePath,'--disabled','--json')
  $null=Cli-Json @('mod','user-config','enable',$mod.id,'--yes','--json')
  $settings=Resolve-SettingsJson (Get-Content -Raw -LiteralPath (Asset $mod.settings))
  if($component -eq 'taskbar-position' -and $Request.PSObject.Properties['taskbarSide']){
   if($Request.taskbarSide -notin @('left','right')){throw 'Ungültige Taskleistenposition.'}
   $value=$settings|ConvertFrom-Json;$value.taskbarLocation=$Request.taskbarSide;$settings=$value|ConvertTo-Json -Depth 30
  }
  $settingsPath=$sourcePath+'.json';[IO.File]::WriteAllText($settingsPath,$settings,[Text.UTF8Encoding]::new($false))
  $null=Cli-Json @('mod','settings','write',$mod.id,$settingsPath,'--json')
  foreach($field in @('includeCustom','excludeCustom','includeExcludeCustomOnly','patternsMatchCriticalSystemProcesses')){
   $value=$mod.config.$field;$args=@('mod','config','set',$mod.id,$field)
   if($value -is [bool]){$args+=([string]$value).ToLowerInvariant()}else{$args+=@($value|Where-Object {$null -ne $_})}
   $args+='--json';$null=Cli-Json $args
  }
  if($original){
   if($original.config.userScope -ne 'active'){
    Record @{kind='modScope';id=$original.id;scope=$original.config.userScope}
    $null=Cli-Json @('mod','user-config','enable',$original.id,'--yes','--json')
   }
   $current=(Cli-Json @('mod','config','get',$original.id,'--json')).config
   Record @{kind='modEnabled';id=$original.id;enabled=(!$current.disabled)}
   $null=Cli-Json @('mod','disable',$original.id,'--json')
  }
  $null=Cli-Json @('mod','enable',$mod.id,'--json')
 }
}
function Apply-Palette {foreach($entry in (Get-Content -Raw -LiteralPath (Asset 'assets/palette.json')|ConvertFrom-Json)){Set-Registry $entry};Set-Registry @{path='Control Panel\Colors';name='Menu';kind='String';value='0 0 0'};Set-Registry @{path='Control Panel\Colors';name='MenuText';kind='String';value='255 0 70'}}
function Apply-Theme {
 $variant=1
 if($Request.PSObject.Properties['themeVariant']){$variant=[int]$Request.themeVariant}
 if($variant -notin 1,2,3,4){throw 'Ungültige Theme-Variante.'}
 $wall=''
 if($variant -in 2,4 -and $Request.components -notcontains 'desktop-black'){
  $wall=Join-Path $AssetRoot 'Wallpaper/BlackPink.jpg'
  Put-File (Asset 'assets/theme/BlackPink.jpg') $wall
 }
 $path=Join-Path $Data 'Themes/BlackPinkStudio.theme'
 $theme=@"
[Theme]
DisplayName=BlackPink Studio

[Control Panel\Colors]
Background=0 0 0

[Control Panel\Desktop]
Wallpaper=$wall
WallpaperStyle=10
TileWallpaper=0

[VisualStyles]
Path=%ResourceDir%\Themes\Aero\Aero.msstyles
AppMode=Dark
SystemMode=Dark
AutoColorization=0
ColorizationColor=0XFFFF0046

[MasterThemeSelector]
MTSM=RJSPBS
"@
 Write-Text $path $theme
 if(!$Sandbox){
  $current=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes' -ErrorAction SilentlyContinue).CurrentTheme
  Record @{kind='activeTheme';path=$current}
  Start-Process -FilePath $path
 }
 Apply-Palette
}
function Apply-Wallpaper {
 $source=Asset 'assets/theme/BlackPink.jpg';$target=Join-Path $AssetRoot 'Wallpaper/1.jpg';Put-File $source $target
 Set-Registry @{path='Control Panel\Desktop';name='Wallpaper';kind='String';value=$target}
 Set-Registry @{path='Control Panel\Desktop';name='WallpaperStyle';kind='String';value='10'}
 $script:Status.restart=$true
}
function Apply-BlackDesktop {
 Set-Registry @{path='Control Panel\Colors';name='Background';kind='String';value='0 0 0'}
 foreach($pair in @(@('Wallpaper',''),@('WallpaperStyle','0'),@('TileWallpaper','0'),@('Pattern',''))){
  Set-Registry @{path='Control Panel\Desktop';name=$pair[0];kind='String';value=$pair[1]}
 }
 $script:Status.restart=$true
}
function Apply-NavigationIcons {
 $icons=@{
  '{f874310e-b6b7-47dc-bc84-b9e6b38f5903}'='explorer-start-grau-pink.ico'
  '{679f85cb-0220-4080-b29b-5540cc05aab6}'='explorer-start-grau-pink.ico'
  '{e88865ea-0e1c-4e20-9aa6-edcd0212c87c}'='explorer-galerie-grau-pink.ico'
 }
 foreach($id in $icons.Keys){
  $file=Join-Path $AssetRoot ('icons/'+$icons[$id])
  Set-Registry @{path=('Software\Classes\CLSID\'+$id+'\DefaultIcon');name='';kind='String';value=($file+',0')}
 }
}
function Apply-CaptionColors {
 $source=Asset 'assets/helpers/PinkWindowChrome.exe'
 $sourceHash=Hash $source
 # Stage upgrades alongside the active copy. The next sign-in starts the new version.
 $target=Join-Path $Data ('WindowChrome/'+$sourceHash.Substring(0,16)+'/PinkWindowChrome.exe')
 $runPath='Software\Microsoft\Windows\CurrentVersion\Run'
 $command='"'+$target+'"'
 $disabled=Join-Path (Split-Path $target) 'disabled'
 $running=$false
 if(!$Sandbox){
  $run=Get-ItemProperty -LiteralPath ('HKCU:\'+$runPath)
  if($run.PSObject.Properties['BlackPinkStudioCaptionColors'] -or (Get-Process BlackPinkCaptionColors -ErrorAction SilentlyContinue)){
   throw 'Den früheren Titelleisten-Helfer zuerst über Sicherungen zurücknehmen.'
  }
  $running=@(Get-Process PinkWindowChrome -ErrorAction SilentlyContinue|Where-Object Path -eq $target).Count -gt 0
  if($running -and (Hash $target) -ne $sourceHash){throw 'Der aktive Titelleisten-Helfer stimmt nicht mit dem Studio-Paket überein.'}
  if($running -and $run.PSObject.Properties['BlackPinkWindowChrome'] -and $run.BlackPinkWindowChrome -eq $command -and !(Test-Path -LiteralPath $disabled)){
   Log 'Pinke Fensterränder und schwarze Titelleisten sind bereits aktiv.'
   return
  }
 }
 if(!(Test-Path -LiteralPath $target) -or (Hash $target) -ne $sourceHash){Put-File $source $target}
 if(!$running){
  $null=Backup-File $disabled
  if(Test-Path -LiteralPath $disabled){Remove-Item -LiteralPath $disabled}
  Record @{kind='windowChromeHelper';path=$target;hash=$sourceHash}
 }
 Set-Registry @{path=$runPath;name='BlackPinkWindowChrome';kind='String';value=$command}
 Log 'Pinke Fensterränder und schwarze Titelleisten starten bei der nächsten Anmeldung.'
 $script:Status.restart=$true
}
function Apply-ExplorerClassic {
 foreach($entry in (Get-Content -Raw -LiteralPath (Asset 'assets/explorer-patcher.json')|ConvertFrom-Json)){Set-Registry $entry}
 if(!$Sandbox -and !(Installed-Product '^ExplorerPatcher')){Run-Installer 'ep_setup.exe' '/silent';$script:Status.restart=$true}
}
function Apply-TaskbarPosition {
 Install-ComponentMods 'taskbar-position'
 $auto=$true;if($Request.PSObject.Properties['autoHide']){$auto=[bool]$Request.autoHide}
 $helper=Join-Path $Data 'Taskbar/PinkWindowChrome.exe'
 $source=Asset 'assets/helpers/PinkWindowChrome.exe'
 if(!$Sandbox){Record @{kind='autohide';value=[BpsNative]::GetAutoHide()}}
 if(!(Test-Path -LiteralPath $helper) -or (Hash $helper) -ne (Hash $source)){Put-File $source $helper}
 Record @{kind='autoHideHelper';path=$helper}
 $arg='off';if($auto){$arg='on'}
 Set-Registry @{path='Software\Microsoft\Windows\CurrentVersion\Run';name='BlackPinkStudioAutoHide';kind='String';value=('"'+$helper+'" autohide '+$arg)}
 if($Sandbox){Write-Text (Join-Path $Data 'autohide.txt') ([int]$auto).ToString();return}
 [BpsNative]::SetAutoHide($auto)
}
function Apply-JdStyle([string]$jd){
 if(Test-JdRunning $jd){throw 'JDownloader zuerst normal schließen.'}
 Install-JdBlackEye $jd
 $target=Safe-Child $jd 'cfg/laf/SyntheticaBlackEyeLookAndFeel.json';Set-JsonValues $target (Get-Content -Raw -LiteralPath (Asset 'assets/jd/laf.json')|ConvertFrom-Json)
 Select-JdBlackEye $jd
 $source=Asset 'assets/jd/my-pink-contrast';foreach($f in Get-ChildItem -LiteralPath $source -File -Recurse){$rel=$f.FullName.Substring($source.Length).TrimStart('\');Put-File $f.FullName (Safe-Child $jd ('themes/my-pink-contrast/'+$rel))}
}
function Find-JdJava([string]$jd){
 $bundled=Join-Path $jd 'jre/bin/java.exe'
 if(Test-Path -LiteralPath $bundled){return $bundled}
 foreach($name in 'java','jre'){
  $runtime=Join-Path $jd $name
  if(Test-Path -LiteralPath $runtime){
   $exe=Get-ChildItem -LiteralPath $runtime -Filter java.exe -File -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
   if($exe){return $exe.FullName}
  }
 }
 if($env:JAVA_HOME){
  $java=Join-Path $env:JAVA_HOME 'bin/java.exe'
  if(Test-Path -LiteralPath $java){return $java}
 }
 $command=Get-Command java.exe -ErrorAction SilentlyContinue
 if($command){return $command.Source}
}
function Select-JdBlackEye([string]$jd){
 $gui=Join-Path $jd 'cfg/org.jdownloader.settings.GraphicalUserInterfaceSettings.json'
 $style=Get-Content -Raw -LiteralPath (Asset 'assets/jd/gui.json')|ConvertFrom-Json
 if(Test-Path -LiteralPath $gui){
  $current=Get-Content -Raw -LiteralPath $gui|ConvertFrom-Json
  if($current.PSObject.Properties['lookandfeeltheme'] -and $current.lookandfeeltheme -eq $style.lookandfeeltheme){return}
 }
 Set-JsonValues $gui $style
}
function Install-JdBlackEye([string]$jd){
 if($Sandbox -or (Test-JdBlackEyeInstalled $jd)){return}
 $java=Find-JdJava $jd
 $launcher=Join-Path $jd 'JDownloader.jar'
 if(!$java -or !(Test-Path -LiteralPath $launcher -PathType Leaf)){throw 'Für BlackEye werden JDownloader.jar und Java benötigt.'}
 Log 'JDownloader: BlackEye wird über den JDownloader-Updater installiert.'
 # The vendor updater can update its launcher and Core.jar, so run it in a separate directory.
 $stage=Safe-Child $RunFolder 'jd-blackeye-updater'
 [IO.Directory]::CreateDirectory($stage)|Out-Null
 try{
  Copy-Item -LiteralPath $launcher -Destination $stage
  $arguments='-Djava.awt.headless=true -Dforce_update_https=true -jar JDownloader.jar -install synthetica-themes -forceupdate -exitafterupdate -norestart'
  # Older launchers first update themselves and exit. Give the updated launcher a second pass.
  foreach($attempt in 1,2){
   $p=Start-Process -FilePath $java -ArgumentList $arguments -WorkingDirectory $stage -WindowStyle Hidden -PassThru `
     -RedirectStandardOutput (Join-Path $RunFolder "jd-update-$attempt.log") `
     -RedirectStandardError (Join-Path $RunFolder "jd-update-$attempt-detail.log")
   try{
    $null=$p.Handle
    if(!$p.WaitForExit(240000)){$p.Kill();$p.WaitForExit();throw 'Zeitlimit beim Download von BlackEye erreicht.'}
   }finally{$p.Dispose()}
   if(Test-JdBlackEyeInstalled $stage){break}
  }
  if(!(Test-JdBlackEyeInstalled $stage)){throw 'Der JDownloader-Updater konnte BlackEye nicht installieren. Details stehen in den jd-update-Protokollen der Sicherung.'}
  $metadataName='libs/laf/synthetica-themes.dep.json'
  $metadata=Get-Content -Raw -LiteralPath (Safe-Child $stage $metadataName)|ConvertFrom-Json
  $files=@($metadata.installed.hashes.PSObject.Properties)
  if($metadata.artefact -ne 'com.jyloo/synthetica-themes' -or 'syntheticaBlackEye.jar' -notin $files.Name){throw 'Der Updater hat kein gültiges BlackEye-Paket bereitgestellt.'}
  foreach($entry in $files){
   if($entry.Name -notmatch '^synthetica[A-Za-z0-9]+\.jar$' -or (Hash (Safe-Child $stage ('libs/laf/'+$entry.Name))) -ne $entry.Value){throw ('Ungültige JDownloader-Designdatei: '+$entry.Name)}
  }
  if(Test-JdRunning $jd){throw 'JDownloader zuerst normal schließen.'}
  foreach($name in @($metadataName)+@($files|ForEach-Object {'libs/laf/'+$_.Name})){
   $destination=Safe-Child $jd $name
   if(!(Test-Path -LiteralPath $destination)){Put-File (Safe-Child $stage $name) $destination}
  }
  $installed=@(Get-JdExtensions $jd)
  if('synthetica-themes' -notin $installed){Write-Text (Jd-ExtensionsFile $jd) (ConvertTo-Json -Compress -InputObject ($installed+@('synthetica-themes')))}
 }finally{
  for($retry=0;$retry -lt 4 -and [IO.Directory]::Exists($stage);$retry++){
   try{[IO.Directory]::Delete($stage,$true)}catch{
    if($retry -lt 3){Start-Sleep -Milliseconds 500}
    else{Log 'Der temporäre JDownloader-Updater-Ordner konnte nicht vollständig bereinigt werden.'}
   }
  }
 }
}
function New-JdCore([string]$inputJar){
 $java=Find-JdJava (Split-Path $inputJar)
 if(!$java){throw 'JDownloader benötigt für die Fortschrittsanpassung eine Java-Laufzeit.'}
 $progress=Join-Path $RunFolder 'jd-progress.jar'
 $output=Join-Path $RunFolder 'jd-columns.jar'
 $classpath=(Asset 'assets/jd/asm-9.7.1.jar')+';'+(Asset 'assets/jd/patch-tools')
 & $java -cp $classpath PatchProgress $inputJar $progress | Out-Host
 if($LASTEXITCODE){throw 'Die JDownloader-Prozentanzeige konnte nicht vorbereitet werden.'}
 & $java -cp $classpath PatchDividers $progress $output (Asset 'assets/jd/patch-3.bin') | Out-Host
 if($LASTEXITCODE){throw 'Die JDownloader-Spaltentrenner konnten nicht vorbereitet werden.'}
 return $output
}
function Apply-JdProgress([string]$jd){
 if(Test-JdRunning $jd){throw 'JDownloader zuerst normal schließen.'}
 $errorText=Check-JdPatches $jd;if($errorText){throw $errorText}
 Install-JdBlackEye $jd
 $errorText=Check-JdPatches $jd;if($errorText){throw $errorText}
 if(!(Test-Path -LiteralPath (Jd-ThemeJar $jd) -PathType Leaf)){throw 'BlackEye fehlt. Die Fortschrittsanpassung benötigt das installierte Design.'}
 $patches=Get-Content -Raw -LiteralPath (Asset 'assets/jd/patches.json')|ConvertFrom-Json
 $generated=@('assets/jd/patch-0.bin','assets/jd/patch-1.bin','assets/jd/patch-2.bin')
 foreach($group in $patches|Group-Object jar){
  $file=Safe-Child $jd $group.Name
  $inputZip=[IO.Compression.ZipFile]::OpenRead($file)
  try {
   $pending=@($group.Group|Where-Object {(Zip-Hash $inputZip $_.entry) -ne $_.after})
  }finally{$inputZip.Dispose()}
  if(!$pending.Count){continue}
  $stage=Join-Path $RunFolder ([IO.Path]::GetFileName($file)+'.stage')
  Copy-Item -LiteralPath $file -Destination $stage
  $compiled=$null
  try{
   if(@($pending|Where-Object file -in $generated).Count){
    if(@($pending|Where-Object file -in $generated).Count -ne 3){throw 'JDownloader enthält eine teilweise angewendete Fortschrittsanpassung.'}
    $compiled=[IO.Compression.ZipFile]::OpenRead((New-JdCore $file))
   }
   $zip=[IO.Compression.ZipFile]::Open($stage,[IO.Compression.ZipArchiveMode]::Update)
   try{
    foreach($patch in $pending){
     if($patch.file -in $generated){
      if((Zip-Hash $compiled $patch.entry) -ne $patch.after){throw ('Generierte JDownloader-Klasse stimmt nicht überein: '+$patch.entry)}
      $source=$compiled.GetEntry($patch.entry).Open()
     }else{$source=[IO.File]::OpenRead((Asset $patch.file))}
     try{
      $old=$zip.GetEntry($patch.entry)
      if($old){$old.Delete()}
      $entry=$zip.CreateEntry($patch.entry,[IO.Compression.CompressionLevel]::Optimal)
      $stream=$entry.Open()
      try{$source.CopyTo($stream)}finally{$stream.Dispose()}
     }finally{$source.Dispose()}
    }
   }finally{$zip.Dispose()}
  }finally{if($compiled){$compiled.Dispose()}}
  $record=Backup-File $file
  $record.afterHash=Hash $stage
  Save-Journal
  $replacement=$file+'.bps-'+[guid]::NewGuid().ToString('N')
  try{Copy-Item -LiteralPath $stage -Destination $replacement;[IO.File]::Replace($replacement,$file,$replacement+'.previous')}
  finally{foreach($temp in @($replacement,($replacement+'.previous'))){if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp}}}
 }
 Select-JdBlackEye $jd
}
 function Swap-SystemFile([string]$staged,[string]$target,[string]$sddl){
 $allowed=Join-Path $env:windir 'SystemResources';$null=Safe-Child $allowed (Split-Path $target -Leaf)
 if([IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($target)) -ne [IO.Path]::GetFullPath($allowed)){throw 'Unzulässiges Systemdateiziel.'}
 [BpsNative]::EnablePrivilege('SeTakeOwnershipPrivilege');[BpsNative]::EnablePrivilege('SeRestorePrivilege')
 $dirAcl=Get-Acl -LiteralPath $allowed;$dirSddl=$dirAcl.Sddl;$old=$target+'.bps-'+[guid]::NewGuid().ToString('N')
 try{
  $dirAcl.SetOwner([Security.Principal.WindowsIdentity]::GetCurrent().User);Set-Acl -LiteralPath $allowed -AclObject $dirAcl
  $admin=[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544');$rule=[Security.AccessControl.FileSystemAccessRule]::new($admin,'FullControl','Allow');$dirAcl.AddAccessRule($rule);Set-Acl -LiteralPath $allowed -AclObject $dirAcl
  $acl=Get-Acl -LiteralPath $target;$acl.SetOwner([Security.Principal.WindowsIdentity]::GetCurrent().User);Set-Acl -LiteralPath $target -AclObject $acl;$acl.AddAccessRule($rule);Set-Acl -LiteralPath $target -AclObject $acl
  Move-Item -LiteralPath $target -Destination $old
  try{Copy-Item -LiteralPath $staged -Destination $target -Force}catch{Move-Item -LiteralPath $old -Destination $target;throw}
  $restore=[Security.AccessControl.FileSecurity]::new();$restore.SetSecurityDescriptorSddlForm($sddl);Set-Acl -LiteralPath $target -AclObject $restore
  Set-Acl -LiteralPath $old -AclObject $restore;Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
 }finally{$restoreDir=[Security.AccessControl.DirectorySecurity]::new();$restoreDir.SetSecurityDescriptorSddlForm($dirSddl);Set-Acl -LiteralPath $allowed -AclObject $restoreDir}
}
function Apply-SystemIcons {
 $icons=@{
  '0'='properties-gray-pink'; '3'='folder-gray-pink'; '4'='folder-gray-pink';
  '8'='drive-pink'; '29'='shortcut-pink'; '31'='recycle-pink'; '32'='recycle-pink'
 }
 foreach($index in $icons.Keys){
  $icon=Join-Path $AssetRoot ('icons/'+$icons[$index]+'.ico')
  Set-Registry @{path='Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons';name=$index;kind='String';value=($icon+',0')}
 }
 Apply-NavigationIcons
 $script:Status.restart=$true
}
function Find-App([string]$exe,[string[]]$candidates){
 foreach($base in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\App Paths','HKLM:\Software\Microsoft\Windows\CurrentVersion\App Paths')){try{$key=Get-Item -LiteralPath ($base+'\'+$exe) -ErrorAction Stop;$p=$key.GetValue('');if($p -and (Test-Path -LiteralPath $p)){return $p}}catch{}}
 foreach($p in $candidates){if($p -and (Test-Path -LiteralPath $p)){return $p}};return $null
}
function Find-Mpc {
 $installed=Installed-Product '^MPC-HC'
 $paths=@((Join-Path $env:ProgramFiles 'MPC-HC/mpc-hc64.exe'),(Join-Path $env:ProgramFiles 'K-Lite Codec Pack/MPC-HC64/mpc-hc64.exe'))
 if($installed -and $installed.PSObject.Properties['InstallLocation'] -and $installed.InstallLocation){
  $paths=@((Join-Path $installed.InstallLocation 'mpc-hc64.exe'))+$paths
 }
 Find-App 'mpc-hc64.exe' $paths
}
function Apply-Shortcuts {
 $folder=Join-Path ([Environment]::GetFolderPath('Programs')) 'BlackPink Studio';if($Sandbox){$folder=Join-Path $Data 'Shortcuts'}
 $apps=@(
  @{name='Explorer';target="$env:windir\explorer.exe";icon='explorer-pink.ico';args='';id='Microsoft.Windows.Explorer'},
  @{name='Windows-Einstellungen';target="$env:windir\explorer.exe";args='ms-settings:';icon='windows-settings-pink.ico';id='windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel'},
  @{name='Chrome';target=(Find-App 'chrome.exe' @((Join-Path $env:ProgramFiles 'Google/Chrome/Application/chrome.exe'),(Join-Path $env:LOCALAPPDATA 'Google/Chrome/Application/chrome.exe')));args='';icon='chrome-pink.ico';id='Chrome'},
  @{name='Firefox';target=(Find-App 'firefox.exe' @((Join-Path $env:ProgramFiles 'Mozilla Firefox/firefox.exe')));args='';icon='firefox-pink.ico';id=''},
  @{name='Steam';target=(Find-App 'steam.exe' @((Join-Path ${env:ProgramFiles(x86)} 'Steam/steam.exe')));args='';icon='steam-pink.ico';id='Steam'},
  @{name='Windhawk';target=(Join-Path $env:ProgramFiles 'Windhawk/windhawk.exe');args='';icon='windhawk-pink.ico';id=''}
 )
 $jd=Find-Jd;if($jd){$apps+=@{name='JDownloader 2';target=(Join-Path $jd 'JDownloader2.exe');args='';icon='jdownloader2-pink.ico';id=''}}
 if(!$Sandbox){
  $startApps=@(Get-StartApps)
  $chat=$startApps|Where-Object Name -eq 'ChatGPT'|Select-Object -First 1
  if($chat){$apps+=@{name=$chat.Name;target="$env:windir\explorer.exe";args=('shell:AppsFolder\'+$chat.AppID);icon='chatgpt-pink.ico';id=$chat.AppID}}
  $mpc=Find-Mpc
  if($mpc){
   $mpcEntry=$startApps|Where-Object {$_.Name -match '^MPC-HC( x64)?$' -and $_.AppID -match 'mpc-hc64\.exe$'}|Select-Object -First 1
   $mpcId='';if($mpcEntry){$mpcId=$mpcEntry.AppID}
   $apps+=@{name='MPC-HC';target=$mpc;args='';icon='mpc-hc-full-pink.ico';id=$mpcId}
  }
 }
 foreach($app in $apps){if(!$app.target -or (!$Sandbox -and !(Test-Path -LiteralPath $app.target))){continue};if($app.name -eq 'Firefox' -and !$Sandbox){$k=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Mozilla\Firefox\TaskBarIDs');if($k){try{$id=$k.GetValue([IO.Path]::GetDirectoryName($app.target));if($id){$app.id=$id}}finally{$k.Close()}}};$target=Join-Path $folder ($app.name+' Pink.lnk');$record=Backup-File $target;[IO.Directory]::CreateDirectory($folder)|Out-Null;if($Sandbox){[IO.File]::WriteAllText($target,$app.name)}else{[BpsNative]::CreateShortcut($target,$app.target,$app.args,(Join-Path $AssetRoot ('icons/'+$app.icon)),$app.id)};$record.afterHash=Hash $target;Save-Journal}
 Log ('Pinke Verknüpfungen: '+$folder+'. Zum Anheften in Windows diese Verknüpfungen verwenden.')
}
function Apply-SearchExclusion {
 if(!$Request.PSObject.Properties['searchFolder'] -or !$Request.searchFolder){throw 'Unter Profile einen Ordner für den Suchausschluss angeben.'}
 $folder=[IO.Path]::GetFullPath([string]$Request.searchFolder)
 if(!(Test-Path -LiteralPath $folder -PathType Container)){throw 'Der auszuschließende Ordner existiert nicht.'}
 if($Sandbox){Write-Text (Join-Path $Data 'search-exclusion.txt') $folder;return}
 Add-Type -LiteralPath (Asset 'WindowsSearchScope.cs')
 $before=[WindowsSearchScope]::Configure($folder,$true,$false)|ConvertFrom-Json
 if($before.includedBefore){$rules=[WindowsSearchScope]::Snapshot($folder);Record @{kind='searchRule';path=$folder;rules=@($rules)};$after=[WindowsSearchScope]::Configure($folder,$true,$true)|ConvertFrom-Json;if($after.includedAfter){throw 'Suchausschluss konnte nicht bestätigt werden.'}}
 Log ('Windows-Suchindex schließt den Ordner aus: '+$folder)
}
function Apply-Component([string]$id){
 switch($id){
  'palette'{Apply-Palette}
  'theme'{Apply-Theme}
  'wallpaper'{Apply-Wallpaper}
  'desktop-black'{Apply-BlackDesktop}
  'explorer-navigation-icons'{Apply-NavigationIcons}
  'caption-colors'{Apply-CaptionColors}
  'explorer-classic'{Apply-ExplorerClassic}
  'taskbar-position'{Apply-TaskbarPosition}
  'system-icons'{Apply-SystemIcons}
  'shortcuts'{Apply-Shortcuts}
  'jd-style'{Apply-JdStyle (Find-Jd)}
  'jd-progress'{Apply-JdProgress (Find-Jd)}
  'search-exclusions'{Apply-SearchExclusion}
  default{Install-ComponentMods $id}
 }
 if($Sandbox -and $Request.PSObject.Properties['injectFailure'] -and $Request.injectFailure -eq $id){throw 'Absichtlicher Testfehler nach Änderung.'}
}
function Rollback-Journal($j){
 $failures=@();$themeRestore=$null;$items=@($j.actions);[array]::Reverse($items)
 foreach($a in $items){try{
  switch($a.kind){
   'file'{
    if($a.PSObject.Properties['afterHash'] -or $a -is [hashtable]){
     if($a.afterHash -and (Test-Path -LiteralPath $a.path)){ $current=Hash $a.path;if($current -ne $a.afterHash -and $current -ne $a.beforeHash){throw ('Datei wurde nach dem Anwenden verändert und bleibt erhalten: '+$a.path)}}
    }
    if($a.existed){if($a.system -and !$Sandbox){if(!(Test-Path -LiteralPath $a.path) -or (Hash $a.path) -ne $a.beforeHash){Swap-SystemFile $a.backup $a.path $a.acl}}else{[IO.Directory]::CreateDirectory((Split-Path $a.path))|Out-Null;Copy-Item -LiteralPath $a.backup -Destination $a.path -Force}}elseif(Test-Path -LiteralPath $a.path){Remove-Item -LiteralPath $a.path -Force}
   }
   'jsonValue'{
    $map=@{};if(Test-Path -LiteralPath $a.path){$obj=Get-Content -Raw -Encoding UTF8 -LiteralPath $a.path|ConvertFrom-Json;foreach($p in $obj.PSObject.Properties){$map[$p.Name]=$p.Value}}
    if($a.existed){$map[$a.name]=$a.value}else{$map.Remove($a.name)}
    if($a.createdFile -and !$map.Count){if(Test-Path -LiteralPath $a.path){Remove-Item -LiteralPath $a.path -Force}}else{Save-Json $map $a.path}
   }
   'registry'{$key=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($a.path);try{if($a.existed){$v=$a.value;if($a.valueKind -eq 'Binary'){$v=[Convert]::FromBase64String($v)}elseif($a.valueKind -eq 'DWord'){$v=[BpsNative]::Dword([long]$v)};$key.SetValue($a.name,$v,[Microsoft.Win32.RegistryValueKind]::$($a.valueKind))}else{$key.DeleteValue($a.name,$false)}}finally{$key.Close()}}
   'autohide'{[BpsNative]::SetAutoHide([bool]$a.value)}
   'autoHideHelper'{
    if(!$Sandbox){
     $helpers=@(Get-Process PinkWindowChrome -ErrorAction SilentlyContinue|Where-Object Path -eq $a.path)
     if($helpers.Count){$helpers|Stop-Process -ErrorAction SilentlyContinue;$helpers|Wait-Process -Timeout 8 -ErrorAction Stop}
    }
   }
   'windowChromeHelper'{
    if(!$Sandbox){
     $helpers=@(Get-Process PinkWindowChrome -ErrorAction SilentlyContinue|Where-Object Path -eq $a.path)
     if($helpers.Count){
      if((Hash $a.path) -ne $a.hash){throw 'Der Fensterrand-Helfer wurde nach dem Anwenden verändert.'}
      $stop=Start-Process -FilePath $a.path -ArgumentList stop -WindowStyle Hidden -Wait -PassThru
      if($stop.ExitCode){throw 'Fensterrand-Helfer konnte nicht zurückgesetzt werden.'}
      $helpers|Wait-Process -Timeout 8 -ErrorAction Stop
     }
    }
   }
   'captionHelper'{
    if(!$Sandbox){
     $helpers=@(Get-Process BlackPinkCaptionColors -ErrorAction SilentlyContinue|Where-Object Path -eq $a.path)
     if($helpers.Count){
      $stop=Start-Process -FilePath $a.path -ArgumentList 'stop' -WindowStyle Hidden -Wait -PassThru
      if($stop.ExitCode){throw 'Titelleisten-Helfer konnte nicht zurückgesetzt werden.'}
      $helpers|Wait-Process -Timeout 8 -ErrorAction SilentlyContinue
     }
    }
   }
   'newMod'{if(Installed-Mods|Where-Object id -eq $a.id){$null=Cli-Json @('mod','remove',$a.id,'--yes','--json')}}
   'modEnabled'{$verb='disable';if($a.enabled){$verb='enable'};$null=Cli-Json @('mod',$verb,$a.id,'--json')}
   'modScope'{$verb='disable';if($a.scope -eq 'none'){$verb='delete'};$null=Cli-Json @('mod','user-config',$verb,$a.id,'--yes','--json')}
   'oldMod'{
    $null=Cli-Json @('mod','install','--file',$a.source,'--disabled','--json');$scopeVerb='disable';if($a.config.userScope -eq 'active'){$scopeVerb='enable'};$null=Cli-Json @('mod','user-config',$scopeVerb,$a.id,'--yes','--json');$p=Join-Path $RunFolder 'restore-mod-settings.json';Save-Json $a.settings $p;$null=Cli-Json @('mod','settings','write',$a.id,$p,'--json')
    foreach($field in @('includeCustom','excludeCustom','includeExcludeCustomOnly','patternsMatchCriticalSystemProcesses')){$v=$a.config.$field;$args=@('mod','config','set',$a.id,$field);if($v -is [bool]){$args+=([string]$v).ToLowerInvariant()}else{$args+=@($v|Where-Object {$null -ne $_})};$args+='--json';$null=Cli-Json $args};if(!$a.config.disabled){$null=Cli-Json @('mod','enable',$a.id,'--json')}
   }
   'activeTheme'{$themeRestore=$a.path}
   'dependency'{}
   'searchRule'{if(!$Sandbox){Add-Type -LiteralPath (Asset 'WindowsSearchScope.cs') -ErrorAction SilentlyContinue;$rules=[Collections.Generic.List[WindowsSearchScope+RuleBackup]]::new();foreach($old in $a.rules){$r=[WindowsSearchScope+RuleBackup]::new();$r.Pattern=$old.Pattern;$r.Included=[bool]$old.Included;$r.Flags=[uint32]$old.Flags;$rules.Add($r)};[WindowsSearchScope]::Restore($a.path,$rules.ToArray())}}
  }
 }catch{$failures+=($a.kind+': '+$_.Exception.Message)}}
 if($themeRestore -and (Test-Path -LiteralPath $themeRestore)){Start-Process -FilePath $themeRestore}
 if($failures.Count){throw ('Rücknahme unvollständig: '+($failures -join '; '))}
}
function Apply-Selection {
 if(!$Sandbox -and ![BpsNative]::IsAdmin()){throw 'Installation benötigt Administratorrechte.'}
 if(!$Sandbox -and $Request.targetSid -ne [BpsNative]::CurrentSid()){throw 'Die Administratoranmeldung gehört zu einem anderen Benutzer. Setup als Zielbenutzer starten.'}
 Check-Integrity
 $ids=@($Request.components);if(!$ids.Count){throw 'Keine Komponente ausgewählt.'}
 if($ids -contains 'wallpaper' -and $ids -contains 'desktop-black'){throw 'Einfarbigen Desktop oder Hintergrundbild auswählen.'}
 if(@($ids|Select-Object -Unique).Count -ne $ids.Count){throw 'Komponenten doppelt angegeben.'}
 $plan=Make-Plan
 foreach($id in $ids){$row=@($plan.rows|Where-Object id -eq $id);if($row.Count -ne 1){throw ('Unbekannte Komponente: '+$id)};if(!$row[0].available){throw ($row[0].name+': '+$row[0].status)}}
 $script:RunFolder=Join-Path $BackupRoot ((Get-Date).ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8));[IO.Directory]::CreateDirectory($RunFolder)|Out-Null
 $script:Journal=@{schema=1;state='applying';targetSid=$Request.targetSid;components=$ids;created=(Get-Date).ToString('o');actions=@()};Save-Journal
 $script:Status.backup=$RunFolder;$script:Status.total=$ids.Count;Publish 'Sicherung wird erstellt.'
 try{
  Copy-Assets
  $ordered=@();if($ids -contains 'theme'){$ordered+='theme'};$ordered+=@($Profile.components|Where-Object {$_.id -in $ids -and $_.id -notin @('theme','palette')}|ForEach-Object id);if($ids -contains 'palette'){$ordered+='palette'}
  foreach($id in $ordered){Publish ('Anwenden: '+$id);Apply-Component $id;$script:Status.completed++;$script:Status.rows+=@{id=$id;state='done'}}
  if(!$Sandbox){[BpsNative]::Refresh()}
  $script:Journal.state='complete';Save-Journal;$script:Status.state='complete';Publish 'Auswahl angewendet. Sicherung wurde gespeichert.'
 }catch{
  $original=$_.Exception.Message;Log ('Fehler: '+$original+'. Änderungen dieses Durchlaufs werden zurückgenommen.')
  try{Rollback-Journal $Journal;$script:Journal.state='rolledBack'}catch{$script:Journal.state='rollbackFailed';$original+=' '+$_.Exception.Message};Save-Journal
  $script:Status.state='failed';Publish $original;throw $original
 }
}
try {
 switch($Mode){
  'Plan'{Check-Integrity;$script:Status.state='plan';$script:Status.plan=Make-Plan;Publish 'Prüfung abgeschlossen.'}
  'Apply'{Apply-Selection}
  'Rollback'{
   if(!$Request -or !$Request.PSObject.Properties['backupPath']){throw 'Sicherung auswählen.'}
   $script:RunFolder=[IO.Path]::GetFullPath([string]$Request.backupPath);$base=[IO.Path]::GetFullPath($BackupRoot).TrimEnd('\')+'\';if(!$RunFolder.StartsWith($base,[StringComparison]::OrdinalIgnoreCase)){throw 'Sicherung liegt außerhalb des Sicherungsordners.'}
   $script:Journal=Get-Content -Raw -LiteralPath (Join-Path $RunFolder 'journal.json')|ConvertFrom-Json
   if(!$Sandbox -and (![BpsNative]::IsAdmin() -or $Journal.targetSid -ne [BpsNative]::CurrentSid())){throw 'Rücknahme als ursprünglicher Benutzer mit Administratorrechten starten.'}
   if($Journal.state -eq 'rolledBack'){throw 'Diese Sicherung wurde bereits zurückgenommen.'}
   $script:Cli=Find-Cli;Rollback-Journal $Journal;$Journal.state='rolledBack';Save-Journal
   if(!$Sandbox){[BpsNative]::Refresh()};$script:Status.state='complete';Publish 'Designänderungen zurückgenommen. Zusätzlich installierte Voraussetzungen bleiben installiert.'
  }
  'SelfTest'{throw 'Selbsttests über tests/Run-Tests.ps1 starten.'}
 }
}catch{$script:Status.state='failed';Publish $_.Exception.Message;Write-Error $_;exit 1}
