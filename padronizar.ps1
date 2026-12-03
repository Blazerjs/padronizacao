# ============================================================
# Padronizacao de notebooks - Vertical Up Offshore
# Executar como Administrador
# Ordem: AnyDesk > PDFgear > Plano de fundo > Office
# ============================================================

# ---- CONFIGURE AQUI ----------------------------------------
$Usuario = "Blazerjs"
$Repo    = "padronizacao"

$Base         = "https://raw.githubusercontent.com/$Usuario/$Repo/main"
$WallpaperUrl = "$Base/wallpaper.png"
$OfficeUrl    = "$Base/OfficeSetup.exe"

# Programas: tenta o winget; se falhar, baixa direto do site oficial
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

# Fixa o wallpaper por politica local (sobrevive a atualizacoes do Windows)
# e impede o usuario de trocar. Use $false para desativar.
$TravarWallpaper = $true
# ------------------------------------------------------------

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ProgressPreference = "SilentlyContinue"   # downloads muito mais rapidos no PS 5.1

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    Write-Host "Execute o PowerShell como ADMINISTRADOR." -ForegroundColor Red
    exit 1
}

$Pasta = "C:\Padrao"
New-Item -ItemType Directory -Path $Pasta -Force | Out-Null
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

# Tipo usado para trocar o wallpaper (so define uma vez)
if (-not ([System.Management.Automation.PSTypeName]'Wallpaper').Type) {
Add-Type @"
using System.Runtime.InteropServices;
public class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@
}

# ---- 1. AnyDesk e PDFgear ----------------------------------
$temWinget = [bool](Get-Command winget -ErrorAction SilentlyContinue)
if (-not $temWinget) {
    Write-Host "winget nao encontrado. Usando download direto." -ForegroundColor Yellow
}

foreach ($app in $Programas) {
    Write-Host "Instalando $($app.Nome) ..." -ForegroundColor Cyan

    if (Test-Instalado $app.Detectar) {
        Write-Host "$($app.Nome) ja esta instalado." -ForegroundColor Green
        continue
    }

    # Tentativa 1: winget
    if ($temWinget) {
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

    # Tentativa 2: download direto do site oficial
    if (-not (Test-Instalado $app.Detectar)) {
        Write-Host "Baixando $($app.Nome) direto do site oficial..." -ForegroundColor Yellow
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
    $Wallpaper = "$Pasta\wallpaper.png"
    Baixar-Arquivo -Url $WallpaperUrl -Destino $Wallpaper -Tipo "png"

    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name Wallpaper      -Value $Wallpaper
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name WallpaperStyle -Value "10"
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name TileWallpaper  -Value "0"

    [Wallpaper]::SystemParametersInfo(20, 0, $Wallpaper, 3) | Out-Null
    Write-Host "Wallpaper aplicado." -ForegroundColor Green

    if ($TravarWallpaper) {
        # Politica local da maquina: WallpaperStyle -> 0 centro, 1 lado a lado, 2 esticar, 3 ajustar, 4 preencher
        $pol = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
        New-Item -Path $pol -Force | Out-Null
        Set-ItemProperty -Path $pol -Name Wallpaper      -Value $Wallpaper -Type String
        Set-ItemProperty -Path $pol -Name WallpaperStyle -Value "4"        -Type String
        Write-Host "Wallpaper fixado por politica local." -ForegroundColor Green
    }

    # Reaplica o wallpaper a cada login (caso driver/atualizacao resete o fundo)
    $reaplicar = "$Pasta\aplicar_wallpaper.ps1"
    $conteudo = @'
$img = "C:\Padrao\wallpaper.png"
if (-not (Test-Path $img)) { exit }
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name Wallpaper      -Value $img
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name WallpaperStyle -Value "10"
Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name TileWallpaper  -Value "0"
Add-Type 'using System.Runtime.InteropServices; public class WP { [DllImport("user32.dll", CharSet=CharSet.Auto)] public static extern int SystemParametersInfo(int a, int b, string c, int d); }'
[WP]::SystemParametersInfo(20, 0, $img, 3) | Out-Null
'@
    Set-Content -Path $reaplicar -Value $conteudo -Encoding UTF8

    $acao    = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$reaplicar`""
    $gatilho = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
    Register-ScheduledTask -TaskName "VerticalUp_Wallpaper" -Action $acao -Trigger $gatilho -Force | Out-Null
    Write-Host "Tarefa de reaplicar wallpaper no login criada." -ForegroundColor Green
} catch {
    Write-Host "Erro no wallpaper: $_" -ForegroundColor Yellow
    $Falhas += "Wallpaper"
}

# ---- 3. Office (instalador proprio) ------------------------
Write-Host "Instalando Microsoft Office ..." -ForegroundColor Cyan
try {
    # Fecha instalador de execucao anterior (evita "arquivo em uso")
    Get-Process -Name "OfficeSetup*", "OfficeClickToRun" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    Remove-Item "$Pasta\OfficeSetup*.exe" -Force -ErrorAction SilentlyContinue

    # Nome unico a cada execucao
    $office = "$Pasta\OfficeSetup_$(Get-Date -Format HHmmss).exe"
    Baixar-Arquivo -Url $OfficeUrl -Destino $office -Tipo "exe"
    Start-Process -FilePath $office -Wait
    Write-Host "Instalador do Office finalizado." -ForegroundColor Green
} catch {
    Write-Host "Erro no Office: $_" -ForegroundColor Yellow
    $Falhas += "Office"
}

# ---- Resumo ------------------------------------------------
Write-Host ""
if ($Falhas.Count -eq 0) {
    Write-Host "Padronizacao concluida sem erros!" -ForegroundColor Green
} else {
    Write-Host "Padronizacao concluida com pendencias:" -ForegroundColor Yellow
    $Falhas | ForEach-Object { Write-Host " - $_" -ForegroundColor Yellow }
}
Stop-Transcript | Out-Null
