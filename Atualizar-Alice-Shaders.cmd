@echo off
title Alice Shaders - atualizador
set "ALICE_EU=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "& ([ScriptBlock]::Create(([IO.File]::ReadAllText($env:ALICE_EU,[Text.Encoding]::UTF8) -split ('#INICI'+'O#'),2)[1]))"
exit /b %errorlevel%
#INICIO#
$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
try { [Console]::OutputEncoding=[Text.Encoding]::UTF8 } catch {}
$repo='carlowxx/alice-shaders'; $casa=Join-Path $env:LOCALAPPDATA 'AliceShaders'; $arqEstado=Join-Path $casa 'estado.json'; $teste=$env:ALICE_TESTE -eq '1'
function Diz($t,$c='Gray'){ Write-Host $t -ForegroundColor $c }
function Fim($cod){ if(-not $teste){ Write-Host ''; Read-Host 'Aperte Enter para fechar' | Out-Null }; exit $cod }
function Sha($f,$alg='SHA256'){ (Get-FileHash -LiteralPath $f -Algorithm $alg).Hash.ToLower() }
function Baixa($url,$para){ $w=New-Object Net.WebClient; $w.Headers.Add('User-Agent','AliceShaders'); try { $w.DownloadFile($url,$para) } finally { $w.Dispose() } }
function Url($p){ (($p -split '/') | % { [Uri]::EscapeDataString($_) }) -join '/' }
function Certa($p){ ($p -match '^(mods|config|resourcepacks)/') -and ($p -notmatch '\.\.') -and ($p -notmatch '[:\\]') }
try {
  Diz ''; Diz '  Alice Shaders - atualizador' 'Cyan'; Diz ''
  New-Item -ItemType Directory -Force $casa | Out-Null
  $e=@{ pasta=''; config=@{}; mods=@() }
  if(Test-Path $arqEstado){ $j=Get-Content -Raw -Encoding UTF8 $arqEstado | ConvertFrom-Json; $e.pasta=[string]$j.pasta; $e.mods=@($j.mods); foreach($p in $j.config.PSObject.Properties){ $e.config[$p.Name]=$p.Value } }
  # 1. achar a pasta do jogo
  $pasta=$e.pasta; if($env:ALICE_PASTA){ $pasta=$env:ALICE_PASTA }
  if(-not $pasta -or -not (Test-Path (Join-Path $pasta 'mods'))){
    $ach=@(Get-ChildItem (Join-Path $env:USERPROFILE 'curseforge\minecraft\Instances') -Directory -EA SilentlyContinue | ? { Test-Path (Join-Path $_.FullName 'mods\arvore-de-classes-*.jar') })
    if($ach.Count -eq 1){ $pasta=$ach[0].FullName }
    elseif($ach.Count -gt 1){ Diz 'Achei mais de um. Qual e o certo?' 'Yellow'; for($i=0;$i -lt $ach.Count;$i++){ Diz "  $($i+1) - $($ach[$i].Name)" }; $n=[int](Read-Host 'Numero'); $pasta=$ach[$n-1].FullName }
    else { Diz 'Nao achei o Alice Shaders no CurseForge.' 'Yellow'; Diz 'Importe o pacote primeiro e abra este arquivo de novo.'; Diz "O pacote esta em https://github.com/$repo"; Fim 1 }
  }
  if(Test-Path (Join-Path $pasta 'roadmap-fonte')){ Diz 'Este e o jogo do Carlos, de onde saem as versoes. Aqui nao precisa atualizar.' 'Yellow'; Fim 1 }
  Diz "Jogo: $pasta"
  # 2. o jogo precisa estar fechado
  if(Get-Process -EA SilentlyContinue | ? { $_.ProcessName -match '^javaw?$' -and $_.Path -like '*curseforge*' }){ Diz 'O Minecraft esta aberto. Feche ele e tente de novo.' 'Yellow'; Fim 1 }
  # 3. o que tem de novo
  $ref='main'; try { $w=New-Object Net.WebClient; $w.Headers.Add('User-Agent','AliceShaders'); $s=($w.DownloadString("https://api.github.com/repos/$repo/commits/main") | ConvertFrom-Json).sha; if($s -match '^[0-9a-f]{40}$'){ $ref=$s } } catch {}
  $raiz="https://raw.githubusercontent.com/$repo/$ref/"; if($env:ALICE_RAIZ){ $raiz=$env:ALICE_RAIZ }
  $tmp=Join-Path $casa 'baixando'; if(Test-Path $tmp){ Remove-Item -Recurse -Force $tmp }; New-Item -ItemType Directory -Force $tmp | Out-Null
  $fv=Join-Path $tmp 'versao.json'; Baixa ($raiz+'versao.json') $fv; $v=Get-Content -Raw -Encoding UTF8 $fv | ConvertFrom-Json
  $fazer=@(); $falta=@(); $k=0
  foreach($a in $v.arquivos){ if(-not (Certa $a.caminho)){ throw "caminho estranho: $($a.caminho)" }
    $alvo=Join-Path $pasta $a.caminho; if((Test-Path -LiteralPath $alvo) -and (Sha $alvo) -eq $a.sha256){ continue }
    if($a.caminho -like 'config/*' -and $e.config[$a.caminho] -eq $a.sha256){ continue }   # mudou por conta propria: respeita
    $k++; $t=Join-Path $tmp "$k"; Diz "  baixando $($a.caminho)"; Baixa ($raiz+(Url $a.caminho)) $t; if((Sha $t) -ne $a.sha256){ throw "download veio quebrado: $($a.caminho)" }; $fazer+=@{ de=$t; para=$alvo } }
  foreach($m in $v.externos){ if($m.nome -match '[\\/:]' -or $m.nome -match '\.\.'){ throw "nome estranho: $($m.nome)" }
    $alvo=Join-Path $pasta ('mods\'+$m.nome); if((Test-Path -LiteralPath $alvo) -or (Test-Path -LiteralPath ($alvo+'.disabled'))){ continue }
    if(-not $m.url){ $falta+=$m.nome; continue }; if($m.url -notmatch '^https://(edge|mediafilez)\.forgecdn\.net/'){ throw "endereco estranho: $($m.url)" }
    $k++; $t=Join-Path $tmp "$k"; Diz "  baixando $($m.nome)"; Baixa $m.url $t; if((Sha $t 'SHA1') -ne $m.sha1){ throw "download veio quebrado: $($m.nome)" }; $fazer+=@{ de=$t; para=$alvo } }
  # 4. mods que sairam do pacote, ou versao velha dos nossos, vao para mods-antigos (nada e apagado)
  $agora=@($v.arquivos | ? { $_.caminho -like 'mods/*' } | % { $_.caminho.Substring(5) }) + @($v.externos | % { $_.nome })
  $sai=@(Get-ChildItem (Join-Path $pasta 'mods') -Filter *.jar -File | ? { $n=$_.Name; $agora -notcontains $n -and (($e.mods -contains $n) -or @($v.nossos | ? { $n -like "$_*" }).Count) })
  # 5. tudo baixado e conferido: agora troca
  if($sai.Count){ $vel=Join-Path $pasta 'mods-antigos'; New-Item -ItemType Directory -Force $vel | Out-Null; foreach($f in $sai){ Diz "  guardando $($f.Name)"; Move-Item -LiteralPath $f.FullName (Join-Path $vel $f.Name) -Force } }
  foreach($f in $fazer){ New-Item -ItemType Directory -Force (Split-Path $f.para) | Out-Null; Move-Item -LiteralPath $f.de $f.para -Force }
  $cfg=[ordered]@{}; foreach($a in $v.arquivos){ if($a.caminho -like 'config/*'){ $cfg[$a.caminho]=$a.sha256 } }
  [IO.File]::WriteAllText($arqEstado,(@{ pasta=$pasta; versao=$v.versao; config=$cfg; mods=$agora } | ConvertTo-Json -Depth 4),(New-Object Text.UTF8Encoding $false)); Remove-Item -Recurse -Force $tmp
  Diz ''; if($fazer.Count -or $sai.Count){ Diz "Pronto! Atualizado para a versao $($v.versao)." 'Green'; if($v.novidade){ Diz "Novidade: $($v.novidade)" } } else { Diz "Ja estava na versao mais nova ($($v.versao))." 'Green' }
  if($falta.Count){ Diz 'Estes mods so o CurseForge pode baixar. Instale por la:' 'Yellow'; $falta | % { Diz "  $_" } }
  if($teste){ exit 0 }
  # 6. atalho na area de trabalho, uma vez so
  $meu=Join-Path $casa 'Atualizar-Alice-Shaders.cmd'; if($env:ALICE_EU -and $env:ALICE_EU -ne $meu){ Copy-Item -LiteralPath $env:ALICE_EU $meu -Force }
  $cf=Join-Path $env:LOCALAPPDATA 'Programs\CurseForge Windows\CurseForge.exe'; $lnk=Join-Path ([Environment]::GetFolderPath('Desktop')) 'Atualizar Alice Shaders.lnk'
  if(-not (Test-Path $lnk)){ $s=(New-Object -ComObject WScript.Shell).CreateShortcut($lnk); $s.TargetPath=$meu; $s.WorkingDirectory=$casa; if(Test-Path $cf){ $s.IconLocation="$cf,0" }; $s.Save(); Diz 'Deixei um atalho na area de trabalho. Da proxima vez, abra por ele.' 'Cyan' }
  if(Test-Path $cf){ Diz 'Abrindo o CurseForge...'; Start-Process $cf; Start-Sleep 4 } else { Diz 'Agora e so abrir o CurseForge e jogar.'; Fim 0 }
} catch { Diz ''; Diz "Nao deu certo: $($_.Exception.Message)" 'Red'; Diz 'Nada do seu jogo foi apagado. Mande uma foto desta tela para o Carlos.'; Fim 1 }
