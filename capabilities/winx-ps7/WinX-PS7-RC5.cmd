@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "WX_FILE=%~f0"
set "WX_MODE=install"
if /i "%~1"=="/undo" set "WX_MODE=undo"
if /i "%~1"=="/undo-keep-menu" set "WX_MODE=keep"
if /i "%~1"=="/test" set "WX_MODE=test"
set "WX_SYS=%SystemRoot%\System32"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "WX_SYS=%SystemRoot%\Sysnative"
"%WX_SYS%\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command "& ([scriptblock]::Create(([IO.File]::ReadAllText($env:WX_FILE) -split '#===BOOT===',3)[2]))"
set "rc=%errorlevel%"
if not "%WX_MODE%"=="test" pause
exit /b %rc%
#===BOOT===
$ErrorActionPreference='Stop'
$state=Join-Path $env:LOCALAPPDATA 'WinX-PowerShell7\restore.json'
$key='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$prop='DontUsePowerShellOnWinX'
function Digest($bytes){
 [Convert]::ToBase64String([Security.Cryptography.SHA256]::Create().ComputeHash($bytes))
}
function Commit($file,$bytes,$old){
 $dir=Split-Path $file
 [void][IO.Directory]::CreateDirectory($dir)
 $tmp=Join-Path $dir ([guid]::NewGuid().ToString()+'.tmp')
 try{
  [IO.File]::WriteAllBytes($tmp,$bytes)
  if($null -eq $old){[IO.File]::Move($tmp,$file)}
  else{
   if((Digest ([IO.File]::ReadAllBytes($file))) -ne (Digest $old)){throw '文件已被其他程序修改。'}
   [IO.File]::Replace($tmp,$file,($file+'.'+[guid]::NewGuid()+'.bak'))
  }
  if((Digest ([IO.File]::ReadAllBytes($file))) -ne (Digest $bytes)){throw '文件验证失败。'}
 }finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
}
function SaveChange($file,$bytes,$old,$reg){
 $record=@{menuPhase='untouched';target=$exe;file=$file;hash=(Digest $bytes);original=$null;reg=$reg}
 if($null -ne $old){$record.original=[Convert]::ToBase64String($old)}
 if([IO.File]::Exists($state)){throw '已有修改记录。请先运行 /undo 恢复，再重新配置。'}
 Commit $state ([Text.Encoding]::UTF8.GetBytes(($record|ConvertTo-Json))) $null
 Commit $file $bytes $old
}
function SetUndoStage($r,$phase,$keep,[ref]$raw){
 $r | Add-Member -Force -NotePropertyName undoPhase -NotePropertyValue $phase
 $r | Add-Member -Force -NotePropertyName undoKeep -NotePropertyValue ([bool]$keep)
 $next=[Text.Encoding]::UTF8.GetBytes(($r|ConvertTo-Json))
 Commit $state $next $raw.Value
 $raw.Value=$next
}
function ClearCompleted($raw){
 if((Digest ([IO.File]::ReadAllBytes($state))) -cne (Digest $raw)){throw 'UNDO_CHANGED: 恢复记录已变化。'}
 [IO.File]::Delete($state)
 if([IO.File]::Exists($state)){throw 'UNDO_CLEANUP: 记录清理未完成。'}
 Write-Host '撤销完成，已清理恢复记录。'
}
function GuardUndo($r){
 if($null -ne $r.undoPhase){throw "UNDO_PENDING: 撤销未结束 ($($r.undoPhase))，请先执行 /undo。"}
}
function IsOriginal($r,$current){
 return (($null -eq $current -and $null -eq $r.original) -or ($null -ne $current -and $null -ne $r.original -and [Convert]::ToBase64String($current) -ceq $r.original))
}
function RestoreChange([switch]$KeepMenu){
 if(![IO.File]::Exists($state)){Write-Host '没有需要撤销的修改。';return}
 $raw=[IO.File]::ReadAllBytes($state)
 $r=[Text.Encoding]::UTF8.GetString($raw)|ConvertFrom-Json
 if($r.undoPhase -eq 'cleanup'){ClearCompleted $raw;return}
 $resume=$null -ne $r.undoPhase
 if($resume -and ($r.undoPhase -notin 'prepared','unknown' -or $r.undoKeep -isnot [bool])){throw 'UNDO_RECORD: 撤销记录异常。'}
 $legacy=($r.file -like '*.ps1' -or $null -ne $r.reg)
 if($KeepMenu -and !$legacy){throw '此选项仅适用于旧菜单。'}
 $keep=[bool]($KeepMenu -or $r.undoKeep)
 $manage=$false
 if($legacy){
  AssertOriginal $r.reg
  $phase=MenuPhase $r
  if(!$keep){
   $before=ReadMenu
   if($phase -eq 'unknown'){MenuConflict $r $before}
   if($r.undoPhase -eq 'unknown'){throw "UNDO_CONFLICT: 菜单原值 $($r.reg)，现值 $before，撤销写入结果未知。保留记录。若接受当前菜单，请用 /undo-keep-menu。"}
   $manage=($phase -eq 'confirmed' -and $r.reg -eq 1)
   if($manage -and $null -eq $before){throw '菜单值已删除，保留恢复记录。'}
   if(!$manage -or $before -eq 1){$keep=$true;$manage=$false}
  }
 }
 $current=$null
 if([IO.File]::Exists($r.file)){$current=[IO.File]::ReadAllBytes($r.file)}
 $original=IsOriginal $r $current
 if(!$original -and ($null -eq $current -or (Digest $current) -cne $r.hash)){throw '文件后来有变化，保留文件和恢复记录。'}
 if($manage -and $original -and !$resume){throw 'UNDO_CONFLICT: 启动脚本已是原件，旧记录可能来自部分撤销。请核对后使用 /undo-keep-menu。'}
 if(!$resume -or ($keep -and !$r.undoKeep)){
  SetUndoStage $r 'prepared' $keep ([ref]$raw)
 }
 if(!$original){
  if($null -eq $r.original){
   if((Digest ([IO.File]::ReadAllBytes($r.file))) -cne $r.hash){throw '文件已变化。'}
   [IO.File]::Delete($r.file)
  }else{Commit $r.file ([Convert]::FromBase64String($r.original)) $current}
 }
 $restored=$null
 if([IO.File]::Exists($r.file)){$restored=[IO.File]::ReadAllBytes($r.file)}
 if(!(IsOriginal $r $restored)){throw '恢复后文件校验失败。'}
 if($manage){
  SetUndoStage $r 'unknown' $false ([ref]$raw)
  if((ReadMenu) -ne 0){throw 'UNDO_CONFLICT: 菜单已变化，请核对后使用 /undo-keep-menu。'}
  Set-ItemProperty $key $prop 1 -ErrorAction Stop
  if((ReadMenu) -ne 1){throw 'UNDO_CONFLICT: 未确认菜单写入，请核对后使用 /undo-keep-menu。'}
 }
 SetUndoStage $r 'cleanup' $keep ([ref]$raw)
 ClearCompleted $raw
}
function GetShell{
 $paths=@("$env:ProgramFiles\PowerShell\7\pwsh.exe")
 try{$pkg=Get-AppxPackage -Name Microsoft.PowerShell -ErrorAction SilentlyContinue | Where-Object PackageFamilyName -eq 'Microsoft.PowerShell_8wekyb3d8bbwe' | Select-Object -First 1}catch{$pkg=$null;Write-Warning 'MSIX inventory unavailable'}
 if($pkg){
  $paths+="$env:LOCALAPPDATA\Microsoft\WindowsApps\$($pkg.PackageFamilyName)\pwsh.exe"
  $paths+="$env:LOCALAPPDATA\Microsoft\WindowsApps\pwsh.exe"
 }
 foreach($p in ($paths|Select-Object -Unique)){
  if(![IO.File]::Exists($p)){continue}
  try{
   $v=& $p -NoLogo -NoProfile -NonInteractive -Command '$PSVersionTable.PSVersion.ToString()'
   if($p -ne $paths[0]){
    $homePath=& $p -NoProfile -NonInteractive -Command '$PSHOME'
    if("$homePath" -ne $pkg.InstallLocation){continue}
   }
   if($LASTEXITCODE -eq 0 -and "$v" -match '^7\.\d+\.\d+$'){[pscustomobject]@{Path=$p;Version=[version]$v}}
  }catch{}
 }
}
function InstallBundle($rel,$latest){
 $name="PowerShell-$latest.msixbundle"
 $url="https://github.com/PowerShell/PowerShell/releases/download/v$latest/$name"
 $asset=@($rel.assets|Where-Object { $_.name -ceq $name -and $_.browser_download_url -ceq $url })
 if($asset.Count -ne 1 -or $asset[0].digest -notmatch '^sha256:([a-f0-9]{64})$'){throw '未找到带 SHA256 的官方 MSIX Bundle，未执行安装。'}
 $expected=$Matches[1]
 $bundle=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()+'.msixbundle')
 try{
  $ProgressPreference='SilentlyContinue'
  Invoke-WebRequest $url -UseBasicParsing -OutFile $bundle -TimeoutSec 600
  if((Get-FileHash -LiteralPath $bundle -Algorithm SHA256).Hash -ne $expected){throw 'MSIX SHA256 mismatch'}
  Add-AppxPackage -Path $bundle -ErrorAction Stop
 }finally{if([IO.File]::Exists($bundle)){[IO.File]::Delete($bundle)}}
}
function EnsureShell{
 [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
 $rel=Invoke-RestMethod 'https://api.github.com/repos/PowerShell/PowerShell/releases/latest' -TimeoutSec 35 -Headers @{'User-Agent'='WinX-PowerShell7'}
 if($rel.tag_name -notmatch '^v(7\.\d+\.\d+)$' -or $rel.prerelease){throw '无法确认最新版 PowerShell 7。'}
 $latest=[version]$Matches[1]
 $best=GetShell|Sort-Object Version -Descending|Select-Object -First 1
 Write-Host "最新稳定版 $latest   本机 $($best.Version)"
 if($best -and $best.Version -ge $latest){return $best.Path}
 $arch=$env:PROCESSOR_ARCHITECTURE
 if($arch -eq 'AMD64'){$arch='x64'}
 $name="PowerShell-$latest-win-$arch.msi"
 $asset=$rel.assets|Where-Object name -eq $name|Select-Object -First 1
 $url="https://github.com/PowerShell/PowerShell/releases/download/v$latest/$name"
 if($asset.browser_download_url -eq $url){
  $msi=Join-Path ([IO.Path]::GetTempPath()) ("PowerShell-"+[guid]::NewGuid()+'.msi')
  try{
   Write-Host "正在下载 $name 并验证微软签名…"
   $ProgressPreference='SilentlyContinue'
   Invoke-WebRequest $url -UseBasicParsing -OutFile $msi -TimeoutSec 600
   $sig=Get-AuthenticodeSignature -LiteralPath $msi
   if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch '(^|, )CN=Microsoft Corporation(,|$)'){throw '微软签名验证失败。'}
   if($asset.digest -match '^sha256:(\w+)$' -and (Get-FileHash $msi).Hash -ne $Matches[1]){throw '下载校验失败。'}
   $proc=Start-Process "$env:SystemRoot\System32\msiexec.exe" -ArgumentList ('/i "'+$msi+'" /passive /norestart') -Wait -PassThru
   if($proc.ExitCode -notin 0,3010){throw "安装失败 $($proc.ExitCode)"}
  }finally{if([IO.File]::Exists($msi)){[IO.File]::Delete($msi)}}
 }else{
  Write-Host '直接安装当前用户的 MSIX 包，保留已有 MSI，不走 WinGet 跨类型升级。'
  $prior="$env:ProgramFiles\PowerShell\7\pwsh.exe"
  $present=[IO.File]::Exists($prior)
  InstallBundle $rel $latest
  if($present -and ![IO.File]::Exists($prior)){throw '原 MSI 路径不可用，停止配置。'}
  $verified=GetShell|Where-Object {$_.Path -ne $prior -and $_.Version -ge $latest}|Sort-Object Version -Descending|Select-Object -First 1
  if(!$verified){throw "MSIX 安装后未验证到 $latest。请检查 Microsoft.PowerShell 包注册及 pwsh 执行别名。未切换。"}
  Write-Host "MSIX verified $($verified.Version) $($verified.Path)"
  return $verified.Path
 }
 $best=GetShell|Sort-Object Version -Descending|Select-Object -First 1
 if(!$best -or $best.Version -lt $latest){throw 'MSI 安装后版本未达到要求。'}
 return $best.Path
}
function ResumeManaged($file,$exe){
 if(![IO.File]::Exists($state)){return}
 $r=Get-Content -LiteralPath $state -Raw -Encoding UTF8|ConvertFrom-Json
 GuardUndo $r
 if($r.file -ne $file){throw '已有另一配置的记录，请先 /undo'}
 $bytes=$null
 if([IO.File]::Exists($file)){$bytes=[IO.File]::ReadAllBytes($file)}
 if($null -ne $bytes -and (Digest $bytes) -eq $r.hash){
  if($r.target -eq $exe){return}
 }elseif(!(($null -eq $bytes -and $null -eq $r.original) -or ($null -ne $bytes -and [Convert]::ToBase64String($bytes) -ceq $r.original))){
  throw '配置已变化，拒绝覆盖。'
 }
 RestoreChange
}
function ReadProfileBytes($bytes){
 $enc=[Text.UTF8Encoding]::new($false,$true)
 $n=0
 $head=[BitConverter]::ToString($bytes,0,[Math]::Min(4,$bytes.Length))
 switch -Regex ($head){
  '^FF-FE-00-00' {$enc=[Text.UTF32Encoding]::new($false,$true,$true);$n=4;break}
  '^00-00-FE-FF' {$enc=[Text.UTF32Encoding]::new($true,$true,$true);$n=4;break}
  '^FF-FE' {$enc=[Text.UnicodeEncoding]::new($false,$true,$true);$n=2;break}
  '^FE-FF' {$enc=[Text.UnicodeEncoding]::new($true,$true,$true);$n=2;break}
  '^EF-BB-BF' {$n=3}
 }
 return $enc.GetString($bytes,$n,$bytes.Length-$n)
}
function MenuEntry{
 $k=Get-Item -LiteralPath $key -ErrorAction Stop
 try{
  if($k.GetValueNames() -notcontains $prop){return $null}
  return @{kind=$k.GetValueKind($prop).ToString();value=$k.GetValue($prop,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)}
 }finally{$k.Dispose()}
}
function ReadMenu{
 $entry=MenuEntry
 if($null -eq $entry){return $null}
 if($entry.kind -ne 'DWord' -or $entry.value -isnot [int] -or $entry.value -notin 0,1){
  throw 'MENU_INVALID: 仅支持值不存在或 REG_DWORD 0、1。'
 }
 return $entry.value
}
function AssertOriginal($value){
 # ConvertFrom-Json may materialize journal integers as Int64.
 if($null -ne $value -and (($value -isnot [int] -and $value -isnot [long]) -or $value -notin 0,1)){throw 'MENU_RECORD: 无效的菜单恢复记录。'}
}
function MenuPhase($r){
 if($null -ne $r.menuPhase){
  if($r.menuPhase -isnot [string] -or $r.menuPhase -notin 'untouched','unknown','confirmed'){throw 'MENU_RECORD: 未知的写入阶段。'}
  return $r.menuPhase
 }
 # RC3 completed transitions can be identified. Earlier unfinished records cannot.
 if($r.reg -ne 1){return 'untouched'}
 if($r.menuPending -is [bool] -and !$r.menuPending){return 'confirmed'}
 return 'unknown'
}
function MenuConflict($r,$now){
 if($null -eq $now){$now='不存在'}
 throw "MENU_CONFLICT: 原值 $($r.reg)，现值 $now。上次写入结果未知，无法判断是谁修改了菜单。已保留菜单、启动脚本和记录 $state 。若决定保留当前菜单并撤销启动脚本，请明确使用 /undo-keep-menu。"
}
function VerifyMenu($r){
 GuardUndo $r
 AssertOriginal $r.reg
 $now=ReadMenu
 $phase=MenuPhase $r
 if($phase -eq 'unknown'){MenuConflict $r $now}
 $expected=$r.reg
 if($phase -eq 'confirmed' -and $r.reg -eq 1){$expected=0}
 if($now -ne $expected){throw 'MENU_DRIFT: 菜单设置已改变，未覆盖。请核对后运行 /undo。'}
}
function PreflightMenu($file){
 if([IO.File]::Exists($state)){
  $r=Get-Content -LiteralPath $state -Raw -Encoding UTF8|ConvertFrom-Json
  if($r.file -ne $file){throw '已有其他配置的记录，请先 /undo。'}
  VerifyMenu $r
 }else{[void](ReadMenu)}
}
function CheckSwitch{
 $raw=[IO.File]::ReadAllBytes($state)
 $r=[Text.Encoding]::UTF8.GetString($raw)|ConvertFrom-Json
 VerifyMenu $r
 if($r.reg -ne 1 -or (MenuPhase $r) -ne 'untouched'){return}
 # Persist uncertainty BEFORE touching the registry. Only this invocation may proceed.
 $r.menuPhase='unknown'
 $intent=[Text.Encoding]::UTF8.GetBytes(($r|ConvertTo-Json))
 Commit $state $intent $raw
 if((ReadMenu) -ne 1){MenuConflict $r (ReadMenu)}
 try{
  Set-ItemProperty $key $prop 0 -ErrorAction Stop
  if((ReadMenu) -ne 0){throw '菜单写入未确认。'}
  $r.menuPhase='confirmed'
  Commit $state ([Text.Encoding]::UTF8.GetBytes(($r|ConvertTo-Json))) $intent
 }catch{
  Write-Warning $_.Exception.Message
  MenuConflict $r (ReadMenu)
 }
 Write-Host '请注销后重新登录。'
}
function Legacy($exe){
 Write-Host '旧式 Win+X 仍显示 Windows PowerShell。将修改当前用户 5.1 控制台配置，让资源管理器启动的无参数交互窗口自动进入 7，包括部分其他快捷方式。'
 if((Read-Host '输入 Y 启用，其他键跳过') -ne 'Y'){throw '已跳过切换。'}
 if((Get-ExecutionPolicy) -in 'Restricted','AllSigned'){throw '当前执行策略不允许加载此启动脚本。未降低安全策略。'}
 $file=$PROFILE.CurrentUserCurrentHost
 PreflightMenu $file
 ResumeManaged $file $exe
 $old=$null
 $text=''
 if([IO.File]::Exists($file)){
  $old=[IO.File]::ReadAllBytes($file)
  $text=ReadProfileBytes $old
  if($text.Contains('# WinX-PS7 begin')){
   if(![IO.File]::Exists($state) -or !$text.Contains($exe.Replace("'","''"))){throw '启动块不匹配。'}
   CheckSwitch
   return
  }
  if($text -match 'SIG # Begin signature block'){throw '已有签名配置，停止修改。'}
 }
 $block=@'
# WinX-PS7 begin
if ($Host.Name -eq 'ConsoleHost' -and [Environment]::UserInteractive -and ![Console]::IsInputRedirected -and ![Console]::IsOutputRedirected -and ([Environment]::GetCommandLineArgs().Count -eq 1 -or (([Environment]::GetCommandLineArgs() | Select-Object -Skip 1) -join ' ') -eq '-NoLogo')) {
    try {
        if ((Get-Process -Id (Get-CimInstance Win32_Process -Filter "ProcessId=$PID").ParentProcessId).ProcessName -eq 'explorer' -and (Test-Path -LiteralPath '__EXE__')) {
            & '__EXE__' -NoLogo
            exit $LASTEXITCODE
        }
    } catch { Write-Warning $_ }
}
# WinX-PS7 end
'@
 $new=$text+[Environment]::NewLine+$block.Replace('__EXE__',$exe.Replace("'","''"))+[Environment]::NewLine
 [void][scriptblock]::Create($new)
 $reg=ReadMenu
 SaveChange $file ([byte[]]([Text.Encoding]::UTF8.GetPreamble()+[Text.Encoding]::UTF8.GetBytes($new))) $old $reg
 CheckSwitch
}
function Terminal($file,$exe,$test){
 ResumeManaged $file $exe
 $old=$null
 $s='{"profiles":{"list":[]}}'
 $bom=$false
 if([IO.File]::Exists($file)){
  $old=[IO.File]::ReadAllBytes($file)
  $bom=$old.Length -ge 3 -and $old[0] -eq 239 -and $old[1] -eq 187 -and $old[2] -eq 191
  $s=(ReadProfileBytes $old)
 }
 $cfg=ConvertFrom-Json -InputObject $s -AsHashtable
 if($cfg.startupActions -or $cfg.firstWindowPreference -eq 'persistedWindowLayout'){throw '已有自定义启动动作或窗口恢复设置，停止以避免覆盖。'}
 $id='{c5be7ce1-24a1-4476-8815-69be3975d337}'
 $cmd='"'+$exe+'"'
 $profile=@{guid=$id;name='PowerShell 7 (Win+X)';commandline=$cmd;hidden=$false}
 $existing=@($cfg.profiles.list|Where-Object guid -eq $id)
 if($existing.Count -and ($existing.Count -ne 1 -or $existing[0].commandline -ne $cmd -or $existing[0].hidden)){throw '专用配置冲突。'}
 if($existing.Count -and $cfg.defaultProfile -eq $id){Write-Host '已配置，无需修改。';return}
 $rx='(?s)//[^\r\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|[{}\[\]:,]'
 $tokens=@([regex]::Matches($s,$rx)|Where-Object {!$_.Value.StartsWith('/')})
 $depth=0;$profilesAt=-1;$listAt=-1;$defaultAt=-1;$inside=$false
 for($i=0;$i -lt $tokens.Count;$i++){
  $t=$tokens[$i].Value
  if($t -in '{','['){$depth++;continue}
  if($t -in '}',']'){$depth--;if($depth -lt 2){$inside=$false};continue}
  if($tokens[$i+1].Value -ne ':'){continue}
  if($depth -eq 1 -and $t -ceq '"defaultProfile"'){
   if($defaultAt -ge 0 -or !$tokens[$i+2].Value.StartsWith('"')){throw '默认键异常。'}
   $defaultAt=$i+2
  }
  if($depth -eq 1 -and $t -ceq '"profiles"'){
   if($profilesAt -ge 0 -or $tokens[$i+2].Value -ne '{'){throw '不支持旧格式 profiles。'}
   $profilesAt=$i+2;$inside=$true
  }
  if($inside -and $depth -eq 2 -and $t -ceq '"list"'){
   if($listAt -ge 0 -or $tokens[$i+2].Value -ne '['){throw '配置列表异常。'}
   $listAt=$i+2
  }
 }
 $edits=@()
 $root=@()
 if($defaultAt -ge 0){
  $m=$tokens[$defaultAt];$edits+=@{at=$m.Index;len=$m.Length;value='"'+$id+'"'}
 }else{$root+='"defaultProfile":"'+$id+'"'}
 if(!$existing.Count){
  $data=$profile|ConvertTo-Json -Compress
  if($listAt -ge 0){$ix=$listAt;$end=']'}
  elseif($profilesAt -ge 0){$ix=$profilesAt;$end='}';$data='"list":['+$data+']'}
  else{$root+='"profiles":{"list":['+$data+']}';$ix=-1}
  if($ix -ge 0){
   if($tokens[$ix+1].Value -ne $end){$data+=','}
   $edits+=@{at=$tokens[$ix].Index+1;len=0;value=[Environment]::NewLine+$data}
  }
 }
 if($root.Count){
  $data=$root -join ','
  if($tokens[1].Value -ne '}'){$data+=','}
  $edits+=@{at=$tokens[0].Index+1;len=0;value=[Environment]::NewLine+$data}
 }
 foreach($e in ($edits|Sort-Object {$_.at} -Descending)){$s=$s.Remove($e.at,$e.len).Insert($e.at,$e.value)}
 $check=ConvertFrom-Json -InputObject $s -AsHashtable
 if($check.defaultProfile -ne $id -or @($check.profiles.list|Where-Object {$_.guid -eq $id -and $_.commandline -eq $cmd}).Count -ne 1){throw '校验失败。'}
 $enc=[Text.UTF8Encoding]::new($bom,$true)
 SaveChange $file ([byte[]]($enc.GetPreamble()+$enc.GetBytes($s))) $old $null
}
# END FUNCTIONS
try{
 if($env:WX_MODE -eq 'keep'){RestoreChange -KeepMenu;exit 0}
 if($env:WX_MODE -eq 'undo'){RestoreChange;exit 0}
 if($env:WX_MODE -eq 'test'){
  if($PSVersionTable.PSVersion.Major -lt 7){
   if((ReadProfileBytes ([Text.Encoding]::UTF8.GetBytes('中文配置'))) -cne '中文配置'){throw 'UTF8'}
   function TestSwitch{
    $dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    [void][IO.Directory]::CreateDirectory($dir)
    $state=Join-Path $dir 'menu.json'
    $file=Join-Path $dir 'profile.ps1'
    $PROFILE=@{CurrentUserCurrentHost=$file}
    function Read-Host{'Y'}
    function Get-ExecutionPolicy{'RemoteSigned'}
    function MenuEntry{if($null -ne $script:flag){@{kind=$script:kind;value=$script:flag}}}
    function Set-ItemProperty{
     if($script:interrupt){throw 'interrupted'}
     $script:writes++
     $script:flag=$args[2]
     if($script:lockAfter){$script:handle=[IO.File]::Open($state,'Open','Read','Read')}
    }
    function ExpectStop($action,$code){
     $blocked=$false
     try{& $action}catch{if(!$_.Exception.Message.StartsWith($code)){throw};$blocked=$true}
     if(!$blocked){throw "missed $code"}
    }
    $exe='C:\Test\pwsh.exe'
    $script:writes=0
    foreach($v in '1',2,([long]1),-1){
     $script:flag=$v
     $script:kind=if($v -is [string]){'String'}elseif($v -is [long]){'QWord'}else{'DWord'}
     ExpectStop {Legacy $exe} 'MENU_INVALID'
     if([IO.File]::Exists($state) -or [IO.File]::Exists($file)){throw 'invalid initial write'}
    }
    $script:kind='DWord'
    foreach($start in $null,0,1){
     $script:flag=$start
     $script:interrupt=$false
     Legacy $exe
     Legacy $exe
     $bytes=Digest ([IO.File]::ReadAllBytes($file))
     $journal=Digest ([IO.File]::ReadAllBytes($state))
     $count=$script:writes
     $script:flag=1
     ExpectStop {Legacy $exe} 'MENU_DRIFT'
     ExpectStop {Legacy 'C:\New\pwsh.exe'} 'MENU_DRIFT'
     $script:kind='String'
     $script:flag='1'
     ExpectStop {Legacy $exe} 'MENU_INVALID'
     ExpectStop {RestoreChange} 'MENU_INVALID'
     $script:kind='DWord'
     $script:flag=2
     ExpectStop {Legacy $exe} 'MENU_INVALID'
     ExpectStop {RestoreChange} 'MENU_INVALID'
     if($count -ne $script:writes -or $journal -cne (Digest ([IO.File]::ReadAllBytes($state))) -or $bytes -cne (Digest ([IO.File]::ReadAllBytes($file)))){throw 'drift write'}
     $script:flag=1
     RestoreChange
     if($script:flag -ne 1 -or $count -ne $script:writes -or [IO.File]::Exists($state) -or [IO.File]::Exists($file)){throw 'drift undo'}
    }
    if($script:writes -ne 1){throw 'write count'}
    [IO.File]::WriteAllText($file,'# original 中文',[Text.Encoding]::UTF8)
    $original=Digest ([IO.File]::ReadAllBytes($file))
    foreach($case in 'profile','intent','before','after'){
     foreach($edit in $false,$true){
      $script:flag=1
      $script:interrupt=$case -eq 'before'
      $script:lockAfter=$case -eq 'after'
      $script:handle=$null
      $count=$script:writes
      if($case -eq 'profile'){$script:handle=[IO.File]::Open($file,'Open','Read','Read')}
      if($case -eq 'intent'){
       & {function CheckSwitch{};Legacy $exe}
       $script:handle=[IO.File]::Open($state,'Open','Read','Read')
      }
      $failure=$null
      try{Legacy $exe}catch{$failure=$_}finally{if($script:handle){$script:handle.Dispose()}}
      $script:interrupt=$false
      $script:lockAfter=$false
      if(!$failure){throw "expected failure $case"}
      if($case -in 'profile','intent' -and $failure.Exception.GetBaseException().HResult -ne -2147024864){throw $failure}
      $r=Get-Content -LiteralPath $state -Raw -Encoding UTF8|ConvertFrom-Json
      $untouched=$case -in 'profile','intent'
      $expected=if($untouched){'untouched'}else{'unknown'}
      if($r.menuPhase -ne $expected -or $script:flag -ne [int]($case -ne 'after')){throw "wrong state $case"}
      if($edit){$script:flag=1-$script:flag}
      $keep=$script:flag
      $fh=Digest ([IO.File]::ReadAllBytes($file))
      $jh=Digest ([IO.File]::ReadAllBytes($state))
      if($untouched){
       if($edit){ExpectStop {Legacy $exe} 'MENU_DRIFT';ExpectStop {Legacy 'C:\New\pwsh.exe'} 'MENU_DRIFT'}
       RestoreChange
      }else{
       ExpectStop {Legacy $exe} 'MENU_CONFLICT'
       ExpectStop {Legacy 'C:\New\pwsh.exe'} 'MENU_CONFLICT'
       ExpectStop {RestoreChange} 'MENU_CONFLICT'
       if((Digest ([IO.File]::ReadAllBytes($file))) -cne $fh -or (Digest ([IO.File]::ReadAllBytes($state))) -cne $jh){throw 'conflict changed files'}
       RestoreChange -KeepMenu
      }
      if($script:flag -ne $keep -or $script:writes -ne ($count+[int]($case -eq 'after')) -or [IO.File]::Exists($state) -or (Digest ([IO.File]::ReadAllBytes($file))) -cne $original){throw "lost edit $case"}
     }
    }
    $child={
     $ErrorActionPreference='Stop'
     $payload=([IO.File]::ReadAllText($env:WX_FILE) -split '#===BOOT===',3)[2]
     . ([scriptblock]::Create($payload.Substring(0,$payload.IndexOf('# END FUNCTIONS'))))
     $state=$env:WX_TEST_STATE
     function MenuEntry{@{kind='DWord';value=0}}
     function Set-ItemProperty{
      [IO.File]::WriteAllText($state+'.flag',[string]$args[2])
      [Environment]::Exit(73)
     }
     RestoreChange
     exit 74
    }
    foreach($case in 'intent','cleanup','exit','old','keep'){
     foreach($edit in $true,$false){
      $script:flag=1
      $script:kind='DWord'
      [IO.File]::WriteAllText($file,'# original')
      Legacy $exe
      $h=Digest ([IO.File]::ReadAllBytes($file))
      $n=$script:writes
      if($case -eq 'exit'){
       $env:WX_TEST_STATE=$state
       try{
        & "$PSHOME\powershell.exe" -NoProfile -NonInteractive -EncodedCommand ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($child.ToString())))
        if($LASTEXITCODE -ne 73){throw 'missing exit'}
        $script:flag=[int][IO.File]::ReadAllText($state+'.flag')
        if($script:flag -ne 1){throw 'child write'}
       }finally{$env:WX_TEST_STATE=$null}
      }elseif($case -eq 'old'){
       [IO.File]::WriteAllText($file,'# original')
       $script:flag=1
      }else{
       $script:held=$null
       $err=$null
       try{
        if($case -eq 'cleanup'){
         $real=(Get-Command ClearCompleted).ScriptBlock
         & {
          function ClearCompleted($raw){
           $script:held=[IO.File]::Open($state,'Open','Read','Read')
           & $real $raw
          }
          RestoreChange
         }
        }elseif($case -eq 'keep'){
         $script:held=[IO.File]::Open($file,'Open','Read','Read')
         RestoreChange -KeepMenu
        }else{
         $script:held=[IO.File]::Open($state,'Open','Read','Read')
         RestoreChange
        }
       }catch{$err=$_.Exception.GetBaseException()}finally{if($script:held){$script:held.Dispose()}}
       if(!$err -or $err.HResult -ne -2147024864){throw "lock $case $err"}
       if($case -eq 'intent'){
        if((ReadMenu) -ne 0 -or $h -cne (Digest ([IO.File]::ReadAllBytes($file))) -or $script:writes -ne $n){throw 'intent lock wrote'}
        RestoreChange
        if((ReadMenu) -ne 1 -or $script:writes -ne ($n+1)){throw 'normal undo'}
        continue
       }
       if($case -eq 'cleanup'){
        if((ReadMenu) -ne 1 -or $script:writes -ne ($n+1)){throw 'delete lock'}
        [IO.File]::WriteAllText($file,'# later edit')
       }
      }
      if($edit){$script:flag=1-$script:flag}
      $wanted=ReadMenu
      $count=$script:writes
      if($case -ne 'old'){ExpectStop {Legacy 'C:\New\pwsh.exe'} 'UNDO_PENDING'}
      if($case -eq 'exit' -or ($case -eq 'old' -and $edit)){
       $jh=Digest ([IO.File]::ReadAllBytes($state))
       ExpectStop {RestoreChange} 'UNDO_CONFLICT'
       if($jh -cne (Digest ([IO.File]::ReadAllBytes($state)))){throw 'lost journal'}
       RestoreChange -KeepMenu
      }else{RestoreChange}
      $expected=if($case -eq 'cleanup'){'# later edit'}else{'# original'}
      if($script:writes -ne $count -or (ReadMenu) -ne $wanted -or [IO.File]::Exists($state) -or [IO.File]::ReadAllText($file) -cne $expected){throw "undo $case $edit"}
     }
    }
    foreach($pending in $true,$false){
     $script:flag=0
     $oldRecord=[pscustomobject]@{reg=1;menuPending=$pending}
     if($pending){ExpectStop {VerifyMenu $oldRecord} 'MENU_CONFLICT'}else{VerifyMenu $oldRecord}
    }
    ExpectStop {VerifyMenu ([pscustomobject]@{reg=1})} 'MENU_CONFLICT'

   }
   TestSwitch 6>$null
   Write-Host 'PASS undo intent lock, cleanup lock, child exit 73, old residual, migration, keep decision'
   Write-Host 'PASS real locks (profile, intent, confirmation), interrupted setter, edits/no edits, old records'
   Write-Host 'PASS legacy absent/0/1 drift, migration, invalid kind/range, retry and undo'
   function TestRollback{
    $dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
    [void][IO.Directory]::CreateDirectory($dir)
    $state=Join-Path $dir 'test.json'
    $file=Join-Path $dir 'sample.ps1'
    function MenuEntry{if($null -ne $script:flag){@{kind='DWord';value=$script:flag}}}
    function Set-ItemProperty{if($script:allow){$script:flag=1}}
    $script:flag=$null
    $script:allow=$false
    SaveChange $file ([byte[]](65,66)) $null 1
    $script:flag=1
    & {function Set-ItemProperty{$script:flag=0};CheckSwitch}
    $script:flag=$null
    foreach($x in 'deleted','ignored'){
     if($x -eq 'ignored'){$script:flag=0}
     $caught=$false
     try{RestoreChange}catch{$caught=$true}
     if(!$caught -or ![IO.File]::Exists($state)){throw "lost journal $x"}
     if($x -eq 'deleted' -and ![IO.File]::Exists($file)){throw 'file touched'}
    }
    $script:allow=$true
    $blocked=$false
    try{RestoreChange}catch{$blocked=$_.Exception.Message.StartsWith('UNDO_CONFLICT')}
    if(!$blocked){throw 'unconfirmed retry'}
    RestoreChange -KeepMenu
    if($script:flag -ne 0 -or [IO.File]::Exists($state)){throw 'rollback retry'}
    Write-Host 'PASS undo deleted/ignored/retry'
   }
   TestRollback
   function TestBundle{
    function Invoke-RestMethod{
     @{tag_name='v7.7.1';assets=@(@{name='PowerShell-7.7.1.msixbundle';browser_download_url='https://github.com/PowerShell/PowerShell/releases/download/v7.7.1/PowerShell-7.7.1.msixbundle';digest=('sha256:'+('a'*64))})}
    }
    function GetShell{
     [pscustomobject]@{Path="$env:ProgramFiles\PowerShell\7\pwsh.exe";Version=[version]'7.6.11'}
     if($script:ready -and $script:added){[pscustomobject]@{Path='mock-msix';Version=[version]'7.7.1'}}
    }
    function Invoke-WebRequest{param($OutFile) [IO.File]::WriteAllText($OutFile,'mock')}
    function Get-FileHash{@{Hash=('a'*64)}}
    function Add-AppxPackage{$script:added=$true}
    function winget.exe{throw 'unexpected winget 0x8A15008E'}
    $script:ready=$false
    $caught=$false
    try{EnsureShell}catch{$caught=$_.Exception.Message.Contains('MSIX 安装后')}
    if(!$caught){throw 'unverified version'}
    $script:added=$false
    $script:ready=$true
    if((EnsureShell) -ne 'mock-msix'){throw 'bundle'}
    Write-Host 'PASS mock MSI + MSIX, stale version rejected'
   }
   TestBundle
   foreach($bad in @([byte[]](239,187,191,255),[byte[]](255,254,0,216),[byte[]](254,255,0),[byte[]](255))){
    $failed=$false
    try{ReadProfileBytes $bad}catch{$failed=$true}
    if(!$failed){throw 'bad encoding'}
   }
   Write-Host 'PASS strict decoding'
   Write-Host 'PASS PS5 UTF8 + interrupted switch'
   $candidate=GetShell | Sort-Object Version -Descending | Select-Object -First 1
   if(!$candidate -or $candidate.Path -match 'Codex'){throw 'No standalone test shell'}
   Write-Host "PASS standalone $($candidate.Path) $($candidate.Version)"
   & $candidate.Path  -NoProfile -Command "& ([scriptblock]::Create(([IO.File]::ReadAllText(`$env:WX_FILE) -split '#===BOOT===',3)[2]))";exit $LASTEXITCODE}
  $dir=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
  [void][IO.Directory]::CreateDirectory($dir)
  $state=Join-Path $dir 'test.json'
  $file=Join-Path $dir 'settings.json'
  foreach($bad in @([byte[]](239,187,191,123,34,255,34,58,49,125),[byte[]](255,254,123,0,125,0,1))){
   [IO.File]::WriteAllBytes($file,$bad)
   $failed=$false
   try{Terminal $file 'mock'}catch{$failed=$true}
   if(!$failed -or [IO.File]::Exists($state) -or (Digest $bad) -ne (Digest ([IO.File]::ReadAllBytes($file)))){throw 'invalid terminal bytes'}
  }
  Write-Host 'PASS terminal invalid BOM'
  foreach($sample in '{}','{"profiles":{}}','{/*ok*/"profiles":{"list":[{"name":"a"}]},"defaultProfile":"old",}','{"defaultProfile":"x","profiles":{"list":[]}}'){
   [IO.File]::WriteAllText($file,$sample)
   Terminal $file 'C:\Program Files\PowerShell\7\pwsh.exe'
   Terminal $file 'C:\Program Files\PowerShell\7\pwsh.exe'
   Terminal $file 'C:\WindowsApps\pwsh.exe'
   if(!([IO.File]::ReadAllText($file)).Contains('WindowsApps')){throw 'migration'}
   $saved=[IO.File]::ReadAllBytes($file)
   [IO.File]::AppendAllText($file,' ')
   $blocked=$false
   try{Terminal $file 'C:\other\pwsh.exe'}catch{$blocked=$_.Exception.Message.Contains('拒绝覆盖')}
   if(!$blocked){throw 'drift'}
   [IO.File]::WriteAllBytes($file,$saved)
   RestoreChange
   if([IO.File]::ReadAllText($file) -cne $sample){throw 'test failed'}
  }
  Write-Host "PASS $dir";exit 0
 }
 if($PSVersionTable.PSVersion.Major -eq 5){
  if([IO.File]::Exists($state)){GuardUndo (Get-Content -LiteralPath $state -Raw -Encoding UTF8|ConvertFrom-Json)}
  $osBuild=[int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
  if($osBuild -lt 22000 -and (Get-ExecutionPolicy) -in 'Restricted','AllSigned'){throw '此 Win10 策略不支持旧菜单自动转入。未安装、未改策略。可单独安装 PowerShell 7 后从开始菜单打开。'}
  if($osBuild -lt 22000){PreflightMenu $PROFILE.CurrentUserCurrentHost}
  $env:WX_EXE=EnsureShell
  Write-Host "使用 $env:WX_EXE"
  $build=[int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
  if($build -lt 22000){Legacy $env:WX_EXE}
  else{
   $pkg=Get-AppxPackage Microsoft.WindowsTerminal
   if(!$pkg){$pkg=Get-AppxPackage Microsoft.WindowsTerminalPreview}
   if(!$pkg -and (Get-Command winget.exe -ErrorAction SilentlyContinue)){
    & winget.exe install --id Microsoft.WindowsTerminal -e --source winget
    $pkg=Get-AppxPackage Microsoft.WindowsTerminal
   }
   if(!$pkg){Legacy $env:WX_EXE}
   else{
    $env:WX_JOURNAL=$state
    $env:WX_SETTINGS=Join-Path $env:LOCALAPPDATA "Packages\$($pkg.PackageFamilyName)\LocalState\settings.json"
    & $env:WX_EXE -NoProfile -Command "& ([scriptblock]::Create(([IO.File]::ReadAllText(`$env:WX_FILE) -split '#===BOOT===',3)[2]))"
    if($LASTEXITCODE -ne 0){exit 1}
    $record=Get-Content -LiteralPath $state -Raw -Encoding UTF8|ConvertFrom-Json
    if($record.file -ne $env:WX_SETTINGS -or $record.target -ne $env:WX_EXE -or $record.hash -cne (Digest ([IO.File]::ReadAllBytes($env:WX_SETTINGS)))){throw '宿主未验证到配置变更，请检查应用隔离和恢复记录。'}
   }
  }
  Write-Host '请用 Win+X 新开窗口，运行 $PSVersionTable.PSVersion 验证。撤销配置请运行本文件加 /undo。'
 }else{
  $state=$env:WX_JOURNAL
  Terminal $env:WX_SETTINGS $env:WX_EXE
 }
 exit 0
}catch{Write-Host "失败：$($_.Exception.Message)" -ForegroundColor Yellow;exit 1}
