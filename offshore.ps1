# ============================================================
# OFFSHORE - Padronizacao de notebooks (Vertical Up)
# Arquivo: offshore.ps1
# Executar como Administrador
# Ordem: AnyDesk > PDFgear > Plano de fundo > Office
# ============================================================

# ---- CONFIGURE AQUI ----------------------------------------
$Usuario = "Blazerjs"
$Repo    = "padronizacao"

$Base         = "https://raw.githubusercontent.com/$Usuario/$Repo/main"
$WallpaperUrl = "$Base/wallpaper.png"

# Office: instalador oficial da Microsoft (sempre a versao atual)
# Edicao precisa combinar com a licenca, senao o Office nao ativa:
#   O365HomePremRetail  = Microsoft 365 Personal / Family (a mesma do OfficeSetup.exe antigo)
#   O365BusinessRetail  = Microsoft 365 Business Standard / Premium
#   O365ProPlusRetail   = Microsoft 365 E3 / E5
$OfficeUrl    = "https://officecdn.microsoft.com/pr/wsus/setup.exe"
$OfficeEdicao = "O365HomePremRetail"
$OfficeIdioma = "pt-br"

# Programas: baixa direto do site oficial; se falhar, tenta o winget
# Detectar = parte do nome que aparece em "Aplicativos instalados"
$Programas = @(
    @{
        Nome     = "AnyDesk"
        Id       = "AnyDesk.AnyDesk"
        Detectar = "AnyDesk"
        Url      = "https://download.anydesk.com/AnyDesk.exe"
        Args     = '--install "C:\Program Files (x86)\AnyDesk" --start-with-win --create-shortcuts --create-desktop-icon --silent'
    },
    @{
        Nome     = "PDFgear"
        Id       = "PDFgear.PDFgear"
        Detectar = "PDFgear"
        Url      = "https://downloadfiles.pdfgear.com/releases/windows/pdfgear_setup_v3.0.1.exe"
        Args     = "/VERYSILENT /NORESTART"
    }
)

# Fixa o wallpaper por politica em todos os usuarios do notebook (sobrevive a
# atualizacoes do Windows) e impede a troca. Use $false para remover a trava.
$TravarWallpaper = $true
# ------------------------------------------------------------

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"   # downloads muito mais rapidos no PS 5.1

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Write-Host "Execute o PowerShell como ADMINISTRADOR." -ForegroundColor Red
    exit 1
}

$Host.UI.RawUI.WindowTitle = "Offshore"
Write-Host "=== OFFSHORE - Padronizacao de notebooks ===" -ForegroundColor Cyan

$Pasta = "C:\Padrao"
New-Item -ItemType Directory -Path $Pasta -Force | Out-Null
# Usuario comum so le a pasta: nao apaga a imagem nem altera os scripts
# (SIDs: S-1-5-18 = SYSTEM, S-1-5-32-544 = Administradores, S-1-5-32-545 = Usuarios)
icacls $Pasta /setowner "*S-1-5-32-544" /T /C /Q | Out-Null
icacls $Pasta /inheritance:r /grant:r "*S-1-5-18:(OI)(CI)F" "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX" /Q | Out-Null
Start-Transcript -Path "$Pasta\log_$(Get-Date -Format yyyyMMdd_HHmm).txt" | Out-Null

$Falhas = @()

# Baixa um arquivo e confere se e mesmo um .exe ou .png
# (evita tratar pagina de login/bloqueio como se fosse o arquivo)
function Baixar-Arquivo {
    param([string]$Url, [string]$Destino, [string]$Tipo)

    Invoke-WebRequest -Uri $Url -OutFile $Destino -UseBasicParsing

    $fs  = [IO.File]::OpenRead($Destino)
    $buf = New-Object byte[] 4
    $null = $fs.Read($buf, 0, 4)
    $fs.Close()

    $ok = $false
    if ($Tipo -eq "exe") { $ok = ($buf[0] -eq 0x4D -and $buf[1] -eq 0x5A) }
    if ($Tipo -eq "png") { $ok = ($buf[0] -eq 0x89 -and $buf[1] -eq 0x50 -and $buf[2] -eq 0x4E -and $buf[3] -eq 0x47) }

    if (-not $ok) {
        Remove-Item $Destino -Force -ErrorAction SilentlyContinue
        throw "O link nao devolveu um arquivo $Tipo valido (404, login ou bloqueio): $Url"
    }
}

# Confere de verdade se o programa esta instalado (lista de aplicativos do Windows)
function Test-Instalado {
    param([string]$Nome)
    $chaves = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    $achou = Get-ItemProperty $chaves -ErrorAction SilentlyContinue |
             Where-Object { $_.DisplayName -like "*$Nome*" } |
             Select-Object -First 1
    return [bool]$achou
}

# Grava um valor no registro sem apagar os outros valores da chave
function Set-Reg {
    param([string]$Chave, [string]$Nome, [string]$Tipo, [string]$Valor)
    reg.exe add $Chave /v $Nome /t $Tipo /d $Valor /f | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Nao foi possivel gravar $Chave\$Nome" }
}

# Aplica (ou remove) a politica de wallpaper em um usuario. $Raiz = "HKU\<SID>"
function Set-PoliticaWallpaper {
    param([string]$Raiz, [string]$Imagem, [bool]$Travar)

    $sistema   = "$Raiz\Software\Microsoft\Windows\CurrentVersion\Policies\System"
    $desktop   = "$Raiz\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"
    $spotlight = "$Raiz\Software\Policies\Microsoft\Windows\CloudContent"

    Set-Reg "$Raiz\Control Panel\Desktop" "Wallpaper"      "REG_SZ" $Imagem
    Set-Reg "$Raiz\Control Panel\Desktop" "WallpaperStyle" "REG_SZ" "10"
    Set-Reg "$Raiz\Control Panel\Desktop" "TileWallpaper"  "REG_SZ" "0"

    if ($Travar) {
        # Estilo da politica: 0 centro, 1 lado a lado, 2 esticar, 3 ajustar, 4 preencher
        Set-Reg $sistema   "Wallpaper"                          "REG_SZ"    $Imagem
        Set-Reg $sistema   "WallpaperStyle"                     "REG_SZ"    "4"
        Set-Reg $desktop   "NoChangingWallPaper"                "REG_DWORD" "1"
        # Impede o "Destaques do Windows" de assumir o fundo
        Set-Reg $spotlight "DisableSpotlightCollectionOnDesktop" "REG_DWORD" "1"
    } else {
        $remover = @(
            @($sistema, "Wallpaper"), @($sistema, "WallpaperStyle"),
            @($desktop, "NoChangingWallPaper"), @($spotlight, "DisableSpotlightCollectionOnDesktop")
        )
        foreach ($r in $remover) {
            Remove-ItemProperty -Path ("Registry::" + ($r[0] -replace '^HKU', 'HKEY_USERS')) -Name $r[1] -ErrorAction SilentlyContinue
        }
    }
}

# ---- 1. AnyDesk e PDFgear ----------------------------------
$temWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
if (-not $temWinget) {
    Write-Host "winget nao encontrado (sem plano B se o download falhar)." -ForegroundColor Yellow
}

foreach ($app in $Programas) {
    Write-Host "Instalando $($app.Nome) ..." -ForegroundColor Cyan

    if (Test-Instalado $app.Detectar) {
        Write-Host "$($app.Nome) ja esta instalado." -ForegroundColor Green
        continue
    }

    # Tentativa 1: download direto do site oficial
    if (-not (Test-Instalado $app.Detectar)) {
        Write-Host "Baixando $($app.Nome) direto do site oficial..." -ForegroundColor Gray
        try {
            $arq = "$Pasta\$($app.Nome)_setup.exe"
            Baixar-Arquivo -Url $app.Url -Destino $arq -Tipo "exe"
            $proc = Start-Process -FilePath $arq -ArgumentList $app.Args -Wait -PassThru
            Write-Host "Instalador terminou (codigo $($proc.ExitCode))." -ForegroundColor Gray
            Start-Sleep -Seconds 3
        } catch {
            Write-Host "Falha no download de $($app.Nome): $_" -ForegroundColor Red
        }
    }

    # Tentativa 2: winget (so se o download direto falhar)
    if ($temWinget -and -not (Test-Instalado $app.Detectar)) {
        Write-Host "Download direto nao resolveu. Tentando pelo winget..." -ForegroundColor Yellow
        try {
            winget install --id $app.Id --exact --source winget --silent --accept-package-agreements --accept-source-agreements | Out-Host
        } catch { }

        if (-not (Test-Instalado $app.Detectar)) {
            Write-Host "winget nao instalou. Resetando fontes e tentando de novo..." -ForegroundColor Yellow
            try {
                winget source reset --force | Out-Null
                winget source update | Out-Null
                winget install --id $app.Id --exact --source winget --silent --accept-package-agreements --accept-source-agreements | Out-Host
            } catch { }
        }
    }

    # Confirmacao final: so conta como OK se o programa aparece instalado
    if (Test-Instalado $app.Detectar) {
        Write-Host "$($app.Nome) instalado com sucesso." -ForegroundColor Green
    } else {
        Write-Host "$($app.Nome) NAO foi instalado." -ForegroundColor Red
        $Falhas += $app.Nome
    }
}

# ---- 2. Wallpaper padrao -----------------------------------
Write-Host "Aplicando wallpaper..." -ForegroundColor Cyan
try {
    $png       = "$Pasta\wallpaper.png"
    $Wallpaper = "$Pasta\wallpaper.jpg"
    Baixar-Arquivo -Url $WallpaperUrl -Destino $png -Tipo "png"

    # A politica do Windows pede BMP ou JPG, entao converte o PNG
    Add-Type -AssemblyName System.Drawing
    $img = [System.Drawing.Image]::FromFile($png)
    try {
        $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
        $par   = New-Object System.Drawing.Imaging.EncoderParameters 1
        $par.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality, [long]95)
        $img.Save($Wallpaper, $codec, $par)
    } finally { $img.Dispose() }

    # 2.1 Corrige a versao antiga do script: ela gravava a politica no lugar errado
    # (HKLM) e apagava os valores de seguranca (UAC) dessa chave. Aqui so recria,
    # com o padrao do Windows, o que estiver faltando.
    $pol = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
    Remove-ItemProperty -Path $pol -Name Wallpaper, WallpaperStyle -ErrorAction SilentlyContinue
    $padraoUac = @{
        EnableLUA = 1; ConsentPromptBehaviorAdmin = 5; ConsentPromptBehaviorUser = 3
        PromptOnSecureDesktop = 1; EnableInstallerDetection = 1; EnableSecureUIAPaths = 1
        EnableVirtualization = 1; EnableUIADesktopToggle = 0; ValidateAdminCodeSignatures = 0
        FilterAdministratorToken = 0; dontdisplaylastusername = 0; scforceoption = 0
        shutdownwithoutlogon = 1; undockwithoutlogon = 1
    }
    $atuais = (Get-Item $pol).GetValueNames()
    foreach ($nome in $padraoUac.Keys) {
        if ($atuais -notcontains $nome) {
            New-ItemProperty -Path $pol -Name $nome -Value $padraoUac[$nome] -PropertyType DWord | Out-Null
            Write-Host "Restaurado valor padrao do Windows: $nome" -ForegroundColor Yellow
        }
    }

    # 2.2 Politica em todos os usuarios existentes + modelo de novos usuarios
    $alvos = @()
    Get-ChildItem "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList" |
        Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-[\d-]+$' } |
        ForEach-Object {
            $alvos += @{ Sid = $_.PSChildName; Dat = (Join-Path $_.GetValue("ProfileImagePath") "NTUSER.DAT") }
        }
    $alvos += @{ Sid = "Offshore_Default"; Dat = "$env:SystemDrive\Users\Default\NTUSER.DAT" }

    foreach ($alvo in $alvos) {
        $carregou = $false
        try {
            if (-not (Test-Path "Registry::HKEY_USERS\$($alvo.Sid)")) {
                if (-not (Test-Path -LiteralPath $alvo.Dat)) { continue }   # perfil que nao existe mais
                reg.exe load "HKU\$($alvo.Sid)" $alvo.Dat | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "nao foi possivel abrir o perfil" }
                $carregou = $true
            }
            Set-PoliticaWallpaper -Raiz "HKU\$($alvo.Sid)" -Imagem $Wallpaper -Travar $TravarWallpaper
        } catch {
            Write-Host "Wallpaper: falha em $($alvo.Dat): $_" -ForegroundColor Yellow
            $Falhas += "Wallpaper ($($alvo.Dat))"
        } finally {
            if ($carregou) {
                [gc]::Collect(); [gc]::WaitForPendingFinalizers()
                reg.exe unload "HKU\$($alvo.Sid)" | Out-Null
            }
        }
    }

    # 2.3 Reaplica a cada login, para qualquer usuario
    $reaplicar = "$Pasta\aplicar_wallpaper.ps1"
    $conteudo = @'
$img = "C:\Padrao\wallpaper.jpg"
if (-not (Test-Path $img)) { exit }
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name Wallpaper      -Value $img
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name WallpaperStyle -Value "10"
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name TileWallpaper  -Value "0"
Add-Type 'using System.Runtime.InteropServices; public class WP { [DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern int SystemParametersInfo(int a, int b, string c, int d); }'
[WP]::SystemParametersInfo(20, 0, $img, 3) | Out-Null
'@
    Set-Content -Path $reaplicar -Value $conteudo -Encoding UTF8

    $acao    = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$reaplicar`""
    $gatilho = New-ScheduledTaskTrigger -AtLogOn
    $gatilho.Delay = "PT10S"
    $quem    = New-ScheduledTaskPrincipal -GroupId "S-1-5-32-545"
    # Sem estas opcoes o Windows NAO roda a tarefa com o notebook na bateria
    $opcoes  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

    Unregister-ScheduledTask -TaskName "VerticalUp_Wallpaper" -Confirm:$false -ErrorAction SilentlyContinue
    Register-ScheduledTask -TaskName "Offshore_Wallpaper" -Action $acao -Trigger $gatilho -Principal $quem -Settings $opcoes -Force -ErrorAction Stop | Out-Null

    # Aplica agora, sem esperar o proximo login
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File $reaplicar
    Start-ScheduledTask -TaskName "Offshore_Wallpaper" -ErrorAction SilentlyContinue
    Write-Host "Wallpaper configurado. Reinicie para a trava valer." -ForegroundColor Green
} catch {
    Write-Host "Erro no wallpaper: $_" -ForegroundColor Yellow
    $Falhas += "Wallpaper"
}

# ---- 3. Office (site oficial da Microsoft) -----------------
Write-Host "Instalando Microsoft Office ..." -ForegroundColor Cyan
try {
    # Fecha instalador de execucao anterior (evita "arquivo em uso")
    Get-Process -Name "OfficeSetup*", "OfficeClickToRun" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Remove-Item "$Pasta\OfficeSetup*.exe" -Force -ErrorAction SilentlyContinue

    # Nome unico a cada execucao
    $office = "$Pasta\OfficeSetup_$(Get-Date -Format HHmmss).exe"
    Baixar-Arquivo -Url $OfficeUrl -Destino $office -Tipo "exe"

    # So executa se o arquivo for assinado pela Microsoft
    $assinatura = Get-AuthenticodeSignature -FilePath $office
    if ($assinatura.Status -ne "Valid" -or $assinatura.SignerCertificate.Subject -notmatch "O=Microsoft Corporation") {
        throw "O instalador baixado nao tem assinatura valida da Microsoft."
    }

    $config = "$Pasta\office.xml"
    $xml = @"
<Configuration>
  <Add>
    <Product ID="$OfficeEdicao">
      <Language ID="$OfficeIdioma" />
    </Product>
  </Add>
  <Updates Enabled="TRUE" />
  <Display Level="Full" AcceptEULA="TRUE" />
</Configuration>
"@
    Set-Content -Path $config -Value $xml -Encoding UTF8

    Write-Host "Baixando e instalando o Office ($OfficeIdioma). Pode demorar..." -ForegroundColor Gray
    $proc = Start-Process -FilePath $office -ArgumentList "/configure $config" -Wait -PassThru
    if ($proc.ExitCode -ne 0) { throw "o instalador terminou com o codigo $($proc.ExitCode)" }

    # Confere no registro se a edicao foi mesmo instalada
    $c2r = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration" -ErrorAction SilentlyContinue
    if ("$($c2r.ProductReleaseIds)" -notlike "*$OfficeEdicao*") { throw "o Office nao aparece como instalado" }
    Write-Host "Office instalado com sucesso." -ForegroundColor Green
} catch {
    Write-Host "Erro no Office: $_" -ForegroundColor Yellow
    $Falhas += "Office"
}

# ---- Resumo ------------------------------------------------
Write-Host ""
if ($Falhas.Count -eq 0) {
    Write-Host "Offshore: padronizacao concluida sem erros!" -ForegroundColor Green
} else {
    Write-Host "Offshore: padronizacao concluida com pendencias:" -ForegroundColor Yellow
    $Falhas | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}
Stop-Transcript | Out-Null
