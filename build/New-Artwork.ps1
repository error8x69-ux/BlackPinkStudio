param([Parameter(Mandatory)][string]$Assets)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$icons=Join-Path $Assets 'icons'
$theme=Join-Path $Assets 'theme'
$jd=Join-Path $Assets 'jd/my-pink-contrast/org/jdownloader/images'
foreach($dir in $icons,$theme,$jd){[IO.Directory]::CreateDirectory($dir)|Out-Null}
$pink=[Drawing.Color]::FromArgb(255,0,70)
$dark=[Drawing.Color]::FromArgb(24,22,25)
$brush=[Drawing.SolidBrush]::new($dark)
$pen=[Drawing.Pen]::new($pink,3.8)
$pen.StartCap=$pen.EndCap=[Drawing.Drawing2D.LineCap]::Round
$pen.LineJoin=[Drawing.Drawing2D.LineJoin]::Round
function Lines($g,[int[]]$xy){
 $points=@(for($i=0;$i -lt $xy.Length;$i+=2){[Drawing.Point]::new($xy[$i],$xy[$i+1])})
 $g.DrawLines($pen,[Drawing.Point[]]$points)
}
function Draw-Icon($name,$kind){
 $bmp=[Drawing.Bitmap]::new(64,64)
 $g=[Drawing.Graphics]::FromImage($bmp);$g.SmoothingMode='AntiAlias'
 try {
  if($kind -notin 'search','tiles','task','weather','plus','minus'){$g.FillEllipse($brush,3,3,58,58)}
  switch($kind){
   'search'{$g.DrawEllipse($pen,11,11,29,29);Lines $g @(37,37,53,53)}
   'tiles'{foreach($x in 12,34){foreach($y in 12,34){$g.DrawRectangle($pen,$x,$y,16,16)}}}
   'task'{$g.DrawRectangle($pen,12,22,29,24);Lines $g @(23,22,23,14,51,14,51,37,41,37)}
   'home'{Lines $g @(14,31,32,14,50,31,46,31,46,47,19,47,19,31,14,31);Lines $g @(28,47,28,37,37,37,37,47)}
   'gallery'{$g.DrawRectangle($pen,13,16,38,32);$g.DrawEllipse($pen,23,23,5,5);Lines $g @(16,43,32,31,39,39,46,35,50,41)}
   'folder'{Lines $g @(13,46,13,21,28,21,34,26,50,26,50,46,13,46);Lines $g @(16,32,46,32)}
   'drive'{$g.DrawRectangle($pen,13,23,38,23);Lines $g @(18,36,46,36,46,40)}
   'recycle'{Lines $g @(16,22,48,22,44,48,20,48,16,22,26,22,26,16,38,16,38,22);Lines $g @(28,29,28,41);Lines $g @(36,29,36,41)}
   'download'{Lines $g @(32,13,32,38,21,28);Lines $g @(32,38,43,28);Lines $g @(17,42,17,48,47,48,47,42)}
   'chat'{Lines $g @(15,19,49,19,49,40,31,40,23,48,23,40,15,40,15,19);Lines $g @(23,28,41,28);Lines $g @(23,34,36,34)}
   'browser'{$g.DrawEllipse($pen,14,14,36,36);$g.DrawEllipse($pen,23,14,18,36);Lines $g @(15,32,49,32)}
   'media'{Lines $g @(14,21,50,21,50,45,14,45,14,21);Lines $g @(28,27,40,33,28,39,28,27)}
   'mic'{$g.DrawEllipse($pen,25,14,14,23);Lines $g @(19,32,19,37,24,43,40,43,45,37,45,32);Lines $g @(32,44,32,51)}
   'phone'{$g.DrawRectangle($pen,23,14,18,36);Lines $g @(28,43,36,43)}
   'settings'{foreach($y in 21,32,43){Lines $g @(16,$y,48,$y)};$g.DrawRectangle($pen,24,17,5,8);$g.DrawRectangle($pen,37,28,5,8);$g.DrawRectangle($pen,22,39,5,8)}
   'weather'{$g.DrawEllipse($pen,16,11,26,26);Lines $g @(11,43,17,36,25,36,31,28,44,28,52,36,52,45,11,45,11,43)}
   'tool'{Lines $g @(33,12,20,32,31,32,27,52,45,28,34,28,33,12)}
   'arrow'{Lines $g @(17,47,44,20,25,20);Lines $g @(44,20,44,39)}
   'plus'{Lines $g @(17,32,47,32);Lines $g @(32,17,32,47)}
   'minus'{Lines $g @(17,32,47,32)}
   default {Lines $g @(19,14,38,14,46,23,46,49,19,49,19,14);Lines $g @(25,32,39,32);Lines $g @(25,39,39,39)}
  }
  $stream=[IO.MemoryStream]::new()
  try {
   $bmp.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
   $data=$stream.ToArray()
   if($kind -in 'plus','minus'){
    $small=[Drawing.Bitmap]::new($bmp,16,16)
    try{$small.Save((Join-Path $jd ($name+'.png')),[Drawing.Imaging.ImageFormat]::Png)}finally{$small.Dispose()}
    return
   }
   [IO.File]::WriteAllBytes((Join-Path $icons ($name+'.png')),$data)
   $file=[IO.File]::Create((Join-Path $icons ($name+'.ico')))
   $writer=[IO.BinaryWriter]::new($file)
   try {
    $writer.Write([uint16]0);$writer.Write([uint16]1);$writer.Write([uint16]1)
    foreach($v in 64,64,0,0){$writer.Write([byte]$v)}
    $writer.Write([uint16]1);$writer.Write([uint16]32)
    $writer.Write([uint32]$data.Length);$writer.Write([uint32]22);$writer.Write($data)
   }finally{$writer.Dispose()}
  }finally{$stream.Dispose()}
 }finally{$g.Dispose();$bmp.Dispose()}
}
$map=[ordered]@{
 'windows-start-pink'='tiles';'windows-search-pink'='search';'windows-taskview-pink'='task'
 'explorer-start-grau-pink'='home';'explorer-galerie-grau-pink'='gallery'
 'explorer-pink'='folder';'folder-gray-pink'='folder';'drive-pink'='drive';'recycle-pink'='recycle';'shortcut-pink'='arrow'
 'chatgpt-pink'='chat';'chrome-pink'='browser';'firefox-pink'='browser';'jdownloader2-pink'='download'
 'steam-pink'='media';'mpc-hc-full-pink'='media';'wo-mic-pink'='mic';'phone-gray-pink'='phone'
 'windows-settings-pink'='settings';'windhawk-pink'='tool';'weather-pink'='weather'
 'properties-gray-pink'='file';'details-gray-pink'='file';'large-icons-gray-pink'='tiles'
 'tree_plus'='plus';'tree_minus'='minus'
}
foreach($entry in $map.GetEnumerator()){Draw-Icon $entry.Key $entry.Value}
$wall=[Drawing.Bitmap]::new(3840,2160)
$graphics=[Drawing.Graphics]::FromImage($wall)
try{
 $graphics.SmoothingMode='AntiAlias';$graphics.Clear([Drawing.Color]::Black)
 $graphics.TranslateTransform(1920,1080);$graphics.RotateTransform(-24)
 for($i=0;$i -lt 12;$i++){
  $line=[Drawing.Pen]::new([Drawing.Color]::FromArgb(30+$i*8,255,0,70),3+[int]($i/4))
  try{$graphics.DrawEllipse($line,-1280-$i*29,-470-$i*24,2560+$i*58,940+$i*48)}finally{$line.Dispose()}
 }
 $wall.Save((Join-Path $theme 'BlackPink.jpg'),[Drawing.Imaging.ImageFormat]::Jpeg)
}finally{$graphics.Dispose();$wall.Dispose();$pen.Dispose();$brush.Dispose()}
