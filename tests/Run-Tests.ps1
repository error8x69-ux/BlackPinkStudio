param([string]$JDownloaderFixtures)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$root=Split-Path $PSScriptRoot -Parent;$payload=Join-Path $root 'payload';$shell="$env:windir\System32\WindowsPowerShell\v1.0\powershell.exe"
$testRoot=Join-Path $root ('build/tests-'+(Get-Date).ToString('yyyyMMdd-HHmmss'));[IO.Directory]::CreateDirectory($testRoot)|Out-Null
$results=New-Object System.Collections.ArrayList
function Assert($value,[string]$message){if(!$value){throw $message}}
function Json($v,$p){$v|ConvertTo-Json -Depth 40|Set-Content -LiteralPath $p -Encoding UTF8}
function Engine([string]$mode,[string]$sandbox,[string[]]$ids,$extra){
 $name=[guid]::NewGuid().ToString('N');$request=Join-Path $testRoot ($name+'.request.json');$status=Join-Path $testRoot ($name+'.status.json')
 $r=@{targetSid='sandbox';sandboxRoot=$sandbox;components=$ids;themeVariant=1;taskbarSide='right';autoHide=$true};if($extra){foreach($k in $extra.Keys){$r[$k]=$extra[$k]}}
 Json $r $request
 $oldPreference=$ErrorActionPreference;$ErrorActionPreference='Continue'
 try{$output=& $shell -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $payload 'Engine.ps1') -Mode $mode -RequestPath $request -StatusPath $status 2>&1;$exit=$LASTEXITCODE}finally{$ErrorActionPreference=$oldPreference}
 if(!(Test-Path -LiteralPath $status)){throw ('No engine status: '+($output -join "`n"))}
 return @{exit=$exit;status=(Get-Content -Raw -Encoding UTF8 -LiteralPath $status|ConvertFrom-Json);output=$output}
}
function Case([string]$name,[scriptblock]$body){Write-Output ('TEST '+$name);try{& $body;$null=$results.Add(@{name=$name;passed=$true});Write-Output ('PASS '+$name)}catch{$null=$results.Add(@{name=$name;passed=$false;error=$_.Exception.Message});Write-Output ('FAIL '+$name+': '+$_.Exception.Message)}}
function Hash([string]$p){return (Get-FileHash -LiteralPath $p).Hash}
Case 'PowerShell syntax' {
 foreach($f in Get-ChildItem (Join-Path $root 'src') -Filter '*.ps1'){$tokens=$null;$errors=$null;[Management.Automation.Language.Parser]::ParseFile($f.FullName,[ref]$tokens,[ref]$errors)|Out-Null;Assert (!$errors.Count) ($f.Name+': '+(@($errors|ForEach-Object Message) -join ';'))}
}
Case 'Profile excludes failed DWM/theme experiments' {
 $p=Get-Content -Raw -Encoding UTF8 (Join-Path $payload 'profile.json')|ConvertFrom-Json
 Assert ($p.pink -eq '#FF0046') 'Wrong pink'
 Assert (@($p.mods|Where-Object {$_.originalId -in $p.blockedMods}).Count -eq 0) 'Blocked module included'
 Assert (($p.mods|Where-Object originalId -eq 'local@task-manager-complete-pink').version -eq '1.9') 'Bad Task Manager version'
 foreach($f in Get-ChildItem (Join-Path $payload 'assets/mods') -File){$text=Get-Content -Raw -Encoding UTF8 $f.FullName;Assert (!$text.Contains('C:\Users\error')) ('User path leaked: '+$f.Name)}
}
Case 'Windhawk compiler layout check' {
 $tokens=$null;$errors=$null
 $ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'src/Engine.ps1'),[ref]$tokens,[ref]$errors)
 $fn=$ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Find-WindhawkCompiler'},$true)
 Invoke-Expression $fn.Extent.Text
 $folder=Join-Path $testRoot 'Windhawk with spaces'
 [IO.Directory]::CreateDirectory((Join-Path $folder 'Compiler/bin'))|Out-Null
 $cli=Join-Path $folder 'windhawk-cli.exe'
 $ini=Join-Path $folder 'windhawk.ini'
 $compiler=Join-Path $folder 'Compiler/bin/clang++.exe'
 Set-Content $ini @('[Storage]','CompilerPath=')
 Assert (!(Find-WindhawkCompiler $cli)) 'Headless Windhawk was mistaken for a compiler install'
 Set-Content $ini @('[Storage]','CompilerPath=Compiler')
 Assert (!(Find-WindhawkCompiler $cli)) 'Missing compiler executable was accepted'
 [IO.File]::WriteAllText($compiler,'fixture')
 Assert ((Find-WindhawkCompiler $cli) -eq $compiler) 'Installed compiler was not found'
}
Case 'Read-only compatibility plan' {
 $sandbox=Join-Path $testRoot 'plan';$r=Engine 'Plan' $sandbox @() @{}
 Assert ($r.exit -eq 0 -and $r.status.state -eq 'plan') ($r.output -join "`n")
 Assert (!(Test-Path (Join-Path $sandbox 'installed'))) 'Plan changed installed state'
 Assert (@($r.status.plan.rows).Count -ge 24) 'Missing components'
 Assert ($r.status.message -eq 'Prüfung abgeschlossen.') 'Text encoding broken'
}
Case 'Reference profile restores Explorer navigation icons and a black desktop independently' {
 $sandbox=Join-Path $testRoot 'desktop-and-nav';$data=Join-Path $sandbox 'installed'
 $r=Engine 'Apply' $sandbox @('desktop-black','explorer-navigation-icons') @{}
 Assert ($r.exit -eq 0) ($r.output -join [Environment]::NewLine)
 $files=Get-ChildItem (Join-Path $data 'registry') -Filter '*.json'
 $written=@($files|ForEach-Object {Get-Content -Raw $_.FullName|ConvertFrom-Json})
 Assert (@($written|Where-Object {$_.value -like '*explorer-*-grau-pink.ico,0'}).Count -eq 3) 'Navigation icons were not written'
 Assert (@($written|Where-Object {$_.name -eq 'Background' -and $_.value -eq '0 0 0'}).Count -eq 1) 'Desktop color was not applied'
 $undo=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup}
 Assert ($undo.exit -eq 0) ($undo.output -join [Environment]::NewLine)
 Assert (@(Get-ChildItem (Join-Path $data 'registry') -File).Count -eq 0) 'Registry fixtures were not restored'
}
Case 'Taskbar Auto-Hide is registered for login and rolls back' {
 $sandbox=Join-Path $testRoot 'persistent-autohide';$data=Join-Path $sandbox 'installed'
 $r=Engine 'Apply' $sandbox @('taskbar-position') @{autoHide=$false}
 Assert ($r.exit -eq 0) ($r.output -join [Environment]::NewLine)
 $helper=Join-Path $data 'Taskbar/PinkWindowChrome.exe'
 Assert (Test-Path $helper) 'Auto-Hide helper not installed'
 $entry=Get-ChildItem (Join-Path $data 'registry') -Filter '*BlackPinkStudioAutoHide.json'|Select-Object -First 1
 Assert ($null -ne $entry) 'Missing login command'
 Assert ((Get-Content -Raw $entry.FullName|ConvertFrom-Json).value -eq ('"'+$helper+'" autohide off')) 'Auto-Hide preference not written'
 $undo=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup}
 Assert ($undo.exit -eq 0 -and !(Test-Path $helper) -and !(Test-Path $entry.FullName)) 'Auto-Hide login files were not restored'
}
Case 'Selected components only and exact rollback' {
 $sandbox=Join-Path $testRoot 'roundtrip';$data=Join-Path $sandbox 'installed';[IO.Directory]::CreateDirectory((Join-Path $data 'Shortcuts'))|Out-Null
 $sentinel=Join-Path $data 'Shortcuts/Explorer Pink.lnk';[IO.File]::WriteAllText($sentinel,'existing-shortcut');$before=Hash $sentinel
 $r=Engine 'Apply' $sandbox @('palette','menus','shortcuts') @{}
 Assert ($r.exit -eq 0) ($r.output -join "`n")
 Assert (Test-Path (Join-Path $data 'mods/menus.json')) 'Selected menu component missing'
 Assert (!(Test-Path (Join-Path $data 'mods/taskmanager.json'))) 'Unselected component changed'
 Assert ((Get-Content -Raw (Join-Path $data 'registry/Control_Panel_Colors_MenuText.json')|ConvertFrom-Json).value -eq '255 0 70') 'Wrong palette'
 $r2=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup}
 Assert ($r2.exit -eq 0) ($r2.output -join "`n")
 Assert ((Hash $sentinel) -eq $before) 'Existing shortcut not restored'
 Assert (!(Test-Path (Join-Path $data 'mods/menus.json'))) 'New module state not removed'
 Assert (@(Get-ChildItem (Join-Path $data 'Assets') -Recurse -File -ErrorAction SilentlyContinue).Count -eq 0) 'New assets not removed'
}
Case 'Automatic rollback on a mid-apply failure' {
 $sandbox=Join-Path $testRoot 'failure';$r=Engine 'Apply' $sandbox @('palette') @{injectFailure='palette'}
 Assert ($r.exit -ne 0 -and $r.status.state -eq 'failed') 'Failure not reported'
 $j=Get-Content -Raw -Encoding UTF8 (Join-Path $r.status.backup 'journal.json')|ConvertFrom-Json
 Assert ($j.state -eq 'rolledBack') 'Automatic rollback failed'
 Assert (@(Get-ChildItem (Join-Path $sandbox 'installed/registry') -File -ErrorAction SilentlyContinue).Count -eq 0) 'Registry fixture left changed'
}
Case 'Rollback preserves files changed afterwards' {
 $sandbox=Join-Path $testRoot 'foreign-change';$r=Engine 'Apply' $sandbox @('shortcuts') @{};Assert ($r.exit -eq 0) ($r.output -join "`n")
 $file=Join-Path $sandbox 'installed/Shortcuts/Explorer Pink.lnk';[IO.File]::WriteAllText($file,'later-user-edit');$hash=Hash $file
 $r2=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup};Assert ($r2.exit -ne 0) 'Foreign change silently overwritten';Assert ((Hash $file) -eq $hash) 'User edit lost'
}
Case 'Reject unknown components before mutations' {
 $sandbox=Join-Path $testRoot 'invalid';$r=Engine 'Apply' $sandbox @('palette','../unknown') @{}
 Assert ($r.exit -ne 0) 'Unknown component accepted'
 Assert (!(Test-Path (Join-Path $sandbox 'installed'))) 'Invalid request wrote installation files'
}
if($JDownloaderFixtures){
Add-Type -AssemblyName System.IO.Compression.FileSystem
Case 'JDownloader progress fails cleanly if BlackEye cannot be installed' {
 $sandbox=Join-Path $testRoot 'jd-without-theme'
 $jd=Join-Path $sandbox 'JDownloader'
 [IO.Directory]::CreateDirectory($jd)|Out-Null
 $core=Join-Path $jd 'Core.jar'
 Copy-Item (Join-Path $JDownloaderFixtures 'Core.jar') $core
 $before=Hash $core
 $plan=Engine 'Plan' $sandbox @() @{}
 $row=$plan.status.plan.rows|Where-Object id -eq 'jd-progress'
 Assert $row.available 'The matching Core.jar should pass the initial compatibility check'
 $apply=Engine 'Apply' $sandbox @('jd-progress') @{}
 Assert ($apply.exit -ne 0 -and $apply.status.message -match 'BlackEye') 'Missing BlackEye was reported as success'
 Assert ((Hash $core) -eq $before) 'JDownloader Core.jar changed without BlackEye'
}
Case 'JDownloader ZIP-entry patch roundtrip' {
 $sandbox=Join-Path $testRoot 'jd';$jd=Join-Path $sandbox 'JDownloader';[IO.Directory]::CreateDirectory((Join-Path $jd 'libs/laf'))|Out-Null
 $backup=$JDownloaderFixtures
 Copy-Item (Join-Path $backup 'Core.jar') (Join-Path $jd 'Core.jar');Copy-Item (Join-Path $backup 'syntheticaBlackEye.jar') (Join-Path $jd 'libs/laf/syntheticaBlackEye.jar')
 $before=Hash (Join-Path $jd 'Core.jar');$r=Engine 'Apply' $sandbox @('jd-progress') @{}
 Assert ($r.exit -eq 0) ($r.output -join "`n")
 $gui=Join-Path $jd 'cfg/org.jdownloader.settings.GraphicalUserInterfaceSettings.json'
 Assert ((Get-Content -Raw -Encoding UTF8 $gui|ConvertFrom-Json).lookandfeeltheme -eq 'BLACK_EYE') 'Progress-only apply did not select BlackEye'
 $patches=Get-Content -Raw -Encoding UTF8 (Join-Path $payload 'assets/jd/patches.json')|ConvertFrom-Json
 foreach($g in $patches|Group-Object jar){$z=[IO.Compression.ZipFile]::OpenRead((Join-Path $jd $g.Name));try{foreach($p in $g.Group){$entry=$z.GetEntry($p.entry);Assert ($null -ne $entry) ('Missing '+$p.entry);$s=$entry.Open();$sha=[Security.Cryptography.SHA256]::Create();try{$hash=([BitConverter]::ToString($sha.ComputeHash($s))).Replace('-','').ToLowerInvariant();Assert ($hash -eq $p.after) ('Wrong patch '+$p.entry)}finally{$sha.Dispose();$s.Dispose()}}}finally{$z.Dispose()}}
 $r2=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup};Assert ($r2.exit -eq 0) ($r2.output -join "`n");Assert ((Hash (Join-Path $jd 'Core.jar')) -eq $before) 'JAR not restored exactly'
 Assert (!(Test-Path -LiteralPath $gui)) 'Rollback did not remove the generated theme preference'
}
Case 'Reject an incompatible JDownloader class' {
 $sandbox=Join-Path $testRoot 'jd-invalid';$jd=Join-Path $sandbox 'JDownloader';[IO.Directory]::CreateDirectory((Join-Path $jd 'libs/laf'))|Out-Null
 $backup=$JDownloaderFixtures;Copy-Item (Join-Path $backup 'Core.jar') (Join-Path $jd 'Core.jar');Copy-Item (Join-Path $backup 'syntheticaBlackEye.jar') (Join-Path $jd 'libs/laf/syntheticaBlackEye.jar')
 $zip=[IO.Compression.ZipFile]::Open((Join-Path $jd 'Core.jar'),[IO.Compression.ZipArchiveMode]::Update);try{$e=$zip.GetEntry('org/jdownloader/gui/views/downloads/columns/ProgressColumn.class');$e.Delete();$e=$zip.CreateEntry('org/jdownloader/gui/views/downloads/columns/ProgressColumn.class');$s=$e.Open();try{$s.WriteByte(42)}finally{$s.Dispose()}}finally{$zip.Dispose()}
 $before=Hash (Join-Path $jd 'Core.jar');$r=Engine 'Apply' $sandbox @('jd-progress') @{};Assert ($r.exit -ne 0) 'Incompatible class accepted';Assert ((Hash (Join-Path $jd 'Core.jar')) -eq $before) 'Incompatible JAR changed'
}
}
Case 'JDownloader rollback preserves unrelated preferences' {
 $sandbox=Join-Path $testRoot 'jd-preferences';$jd=Join-Path $sandbox 'JDownloader';[IO.Directory]::CreateDirectory((Join-Path $jd 'cfg'))|Out-Null
 [IO.File]::WriteAllText((Join-Path $jd 'Core.jar'),'fixture');$file=Join-Path $jd 'cfg/org.jdownloader.settings.GraphicalUserInterfaceSettings.json';Json @{lookandfeeltheme='OLD_THEME';unrelatedPreference='before'} $file
 $r=Engine 'Apply' $sandbox @('jd-style') @{};Assert ($r.exit -eq 0) ($r.output -join "`n")
 $data=Get-Content -Raw -Encoding UTF8 $file|ConvertFrom-Json;$data.unrelatedPreference='changed-later';Json $data $file
 $r2=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup};Assert ($r2.exit -eq 0) ($r2.output -join "`n");$data=Get-Content -Raw -Encoding UTF8 $file|ConvertFrom-Json;Assert ($data.lookandfeeltheme -eq 'OLD_THEME') 'Theme preference not restored';Assert ($data.unrelatedPreference -eq 'changed-later') 'Unrelated preference overwritten'
}
Case 'Detect tampered package assets' {
 $file=Join-Path $payload 'assets/jd/gui.json';$bytes=[IO.File]::ReadAllBytes($file)
 try{[IO.File]::WriteAllText($file,'tampered');$r=Engine 'Plan' (Join-Path $testRoot 'tamper') @() @{};Assert ($r.exit -ne 0) 'Tampered asset accepted'}finally{[IO.File]::WriteAllBytes($file,$bytes)}
}
Case 'Window chrome and original system icons roundtrip' {
 $sandbox=Join-Path $testRoot 'window-chrome';$data=Join-Path $sandbox 'installed'
 $legacy=Join-Path $data 'WindowChrome/PinkWindowChrome.exe'
 [IO.Directory]::CreateDirectory((Split-Path $legacy))|Out-Null
 [IO.File]::WriteAllText($legacy,'previous helper')
 $legacyHash=Hash $legacy
 $r=Engine 'Apply' $sandbox @('caption-colors','system-icons') @{}
 Assert ($r.exit -eq 0) ($r.output -join [Environment]::NewLine)
 $registry=Get-ChildItem (Join-Path $data 'registry') -File
 $autostart=@($registry|Where-Object Name -Like '*BlackPinkWindowChrome*')
 Assert ($autostart.Count -eq 1) 'No autostart'
 $entry=Get-Content -Raw -Encoding UTF8 $autostart[0].FullName|ConvertFrom-Json
 $helper=$entry.value.Trim('"')
 Assert ((Hash $helper) -eq (Hash (Join-Path $payload 'assets/helpers/PinkWindowChrome.exe'))) 'Wrong caption helper'
 Assert ((Hash $legacy) -eq $legacyHash) 'Upgrade changed the previous helper'
 Assert (@($registry|Where-Object Name -Like '*Explorer_Shell_Icons*').Count -eq 7) 'Missing shell icons'
 $undo=Engine 'Rollback' $sandbox @() @{backupPath=$r.status.backup}
 Assert ($undo.exit -eq 0) ($undo.output -join [Environment]::NewLine)
 Assert (!(Test-Path $helper)) 'Helper was not removed'
 Assert ((Hash $legacy) -eq $legacyHash) 'Rollback changed the previous helper'
 Assert (@(Get-ChildItem (Join-Path $data 'registry') -File).Count -eq 0) 'Registry fixtures were not restored'
}
Add-Type -LiteralPath (Join-Path $root 'src/Native.cs')
Case 'Shortcut grouping uses AppUserModelID' {
 $file=Join-Path $testRoot 'grouping.lnk';[BpsNative]::CreateShortcut($file,"$env:windir\explorer.exe",'shell:AppsFolder\Test.App','', 'Test.App');Assert ([BpsNative]::ReadShortcutAppId($file) -eq 'Test.App') 'AUMID not persisted'
}
Case 'Signed and unsigned Windows DWORD colors' {
 Assert ([BpsNative]::Dword(4294967295) -eq -1) 'Unsigned DWORD conversion failed'
 Assert ([BpsNative]::Dword(-16711610) -eq -16711610) 'Signed accent DWORD conversion failed'
 Assert ([BpsNative]::Dword(2147483648) -eq [int]::MinValue) 'DWORD high bit lost'
}
Case 'Portable settings preserve Windows paths and XAML strings' {
 $tokens=$null;$errors=$null;$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'src/Engine.ps1'),[ref]$tokens,[ref]$errors)
 foreach($name in @('Resolve-Tokens','Resolve-SettingsJson')){$fn=$ast.Find({param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $name},$true);Invoke-Expression $fn.Extent.Text}
 $AssetRoot=Join-Path $testRoot 'Assets with spaces'
 $profile=Get-Content -Raw -Encoding UTF8 (Join-Path $payload 'profile.json')|ConvertFrom-Json
 foreach($mod in $profile.mods){
  $source=Get-Content -Raw -Encoding UTF8 (Join-Path $payload $mod.settings);$before=$source|ConvertFrom-Json
  $resolved=Resolve-SettingsJson $source;$after=$resolved|ConvertFrom-Json
  foreach($p in $before.PSObject.Properties){if($p.Value -is [string]){Assert ($after.($p.Name) -eq (Resolve-Tokens $p.Value)) ('Portable setting changed: '+$mod.id+' '+$p.Name)}}
  Assert (!$resolved.Contains('@@ICONS@@') -and !$resolved.Contains('@@USERPROFILE@@')) ('Unresolved paths: '+$mod.id)
 }
}
Json @($results.ToArray()) (Join-Path $root 'build/test-results.json')
$failed=@($results|Where-Object {!$_.passed});Write-Output ('RESULT '+($results.Count-$failed.Count)+'/'+$results.Count+' passed; fixtures: '+$testRoot)
if($failed.Count){exit 1}
